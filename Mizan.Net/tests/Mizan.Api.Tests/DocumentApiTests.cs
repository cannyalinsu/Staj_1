using System.Net;
using System.Text.Json;
using Mizan.Api.Endpoints;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Documents;
using static Mizan.Api.Tests.ApiFixture;

namespace Mizan.Api.Tests;

// Mükellef belge gönderir, müşavir karar verir; kiracı ayrımı ve sürüm denetimi HTTP üzerinden.
public class DocumentApiTests(ApiFixture api)
{
    private static DocumentFields Fields(decimal total = 1200m) => new(
        Direction.Purchase, DocType.Receipt, "Lokanta", "1234567890", null, "0042", null, null, new DateOnly(2026, 12, 3),
        [new VatLineDto(10, 1090.91m, 109.09m)], total, Payment.Card, Category.Food, null);

    private async Task<(HttpClient Owner, HttpClient Member, Guid CompanyId)> SeedAsync()
    {
        var (email, companyId) = await api.NewOfficeAsync();
        var owner = await api.LoginClientAsync(email);
        var (member, _) = await api.NewMemberAsync(owner, companyId);
        return (owner, member, companyId);
    }

    [Fact]
    public async Task SoruCevapOnayAkisi()
    {
        var (owner, member, companyId) = await SeedAsync();
        using (owner)
        using (member)
        {
            var created = await PostAsync<CreatedResponse>(member, $"/api/firmalar/{companyId}/belgeler",
                new CreateDocumentRequest(Fields(), DocSource.Ocr, Submit: true));

            // Müşavir kuyrukta görür, soru sorar.
            var inbox = await GetAsync<JsonElement>(owner, $"/api/firmalar/{companyId}/kuyruk");
            var row = Assert.Single(inbox.GetProperty("waiting").EnumerateArray());
            Assert.Equal(created.Id, row.GetProperty("id").GetGuid());
            Assert.Equal(HttpStatusCode.OK, await SendAsync(owner, HttpMethod.Post, $"/api/belgeler/{created.Id}/soru",
                new NoteRequest("Tutar 1.250 olmalı", row.GetProperty("version").GetUInt32())));

            // Mükellef soruyu görür, düzeltir, yeniden gönderir.
            var asked = Assert.Single(await GetAsync<List<DocumentDto>>(member, $"/api/firmalar/{companyId}/belgeler?durum=question"));
            Assert.Equal("Tutar 1.250 olmalı", asked.Note);
            Assert.Equal(HttpStatusCode.OK, await SendAsync(member, HttpMethod.Put, $"/api/belgeler/{created.Id}",
                new UpdateDocumentRequest(Fields(1250m), asked.Version)));
            var fixedDoc = await GetAsync<DocumentDto>(member, $"/api/belgeler/{created.Id}");
            Assert.Equal(HttpStatusCode.OK, await SendAsync(member, HttpMethod.Post, $"/api/belgeler/{created.Id}/gonder",
                new VersionRequest(fixedDoc.Version)));

            // Müşavir onaylar; mükellef sonucu görür.
            var sent = await GetAsync<DocumentDto>(owner, $"/api/belgeler/{created.Id}");
            Assert.Equal(DocStatus.Sent, sent.Status);
            Assert.NotEmpty(sent.Entries!);
            Assert.Equal(HttpStatusCode.OK, await SendAsync(owner, HttpMethod.Post, $"/api/belgeler/{created.Id}/onay",
                new VersionRequest(sent.Version)));
            var done = await GetAsync<DocumentDto>(member, $"/api/belgeler/{created.Id}");
            Assert.Equal((DocStatus.Approved, 1250m), (done.Status, done.Total));
        }
    }

    [Fact]
    public async Task FaturaKalemleriGidipGelirTaslakSilinir()
    {
        var (owner, member, companyId) = await SeedAsync();
        using (owner)
        using (member)
        {
            var requestId = Guid.NewGuid();
            var fields = Fields() with
            {
                Direction = Direction.Sale, Type = DocType.EArchive,
                Items = [new InvoiceItemDto("Danışmanlık", 2m, null, 500m, 20)], PartyAddress = "Moda Cad. 1", PartyTaxOffice = "Kadıköy",
            };
            var request = new CreateDocumentRequest(fields, DocSource.Manual, Submit: false, RequestId: requestId);
            var id = (await PostAsync<CreatedResponse>(member, $"/api/firmalar/{companyId}/belgeler", request)).Id;
            Assert.NotEqual(requestId, id);   // kimliği sunucu verir
            Assert.Equal(id, (await PostAsync<CreatedResponse>(member, $"/api/firmalar/{companyId}/belgeler", request)).Id);   // tekrar deneme

            var doc = Assert.Single(await GetAsync<List<DocumentDto>>(member, $"/api/firmalar/{companyId}/belgeler"));
            Assert.Equal(new InvoiceItemDto("Danışmanlık", 2m, "Adet", 500m, 20), Assert.Single(doc.Items));
            Assert.Equal(("Moda Cad. 1", "Kadıköy"), (doc.PartyAddress, doc.PartyTaxOffice));

            var updated = await SendJsonAsync<VersionResponse>(member, HttpMethod.Put, $"/api/belgeler/{id}", new UpdateDocumentRequest(fields with { PartyTaxOffice = "Üsküdar" }, doc.Version));
            Assert.NotEqual(doc.Version, updated.Version);
            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Delete, $"/api/belgeler/{id}?surum={doc.Version}"));
            Assert.Equal(HttpStatusCode.NoContent, await SendAsync(member, HttpMethod.Delete, $"/api/belgeler/{id}?surum={updated.Version}"));
            Assert.Empty(await GetAsync<List<DocumentDto>>(member, $"/api/firmalar/{companyId}/belgeler"));
        }
    }

    [Fact]
    public async Task GonderilmisBelgeSilinemezBaskasininkiBulunamaz()
    {
        var (owner, member, companyId) = await SeedAsync();
        var (_, otherMember, _) = await SeedAsync();
        using (owner)
        using (member)
        using (otherMember)
        {
            var doc = await PostAsync<CreatedResponse>(member, $"/api/firmalar/{companyId}/belgeler", new CreateDocumentRequest(Fields(), DocSource.Qr, true));
            var v = (await GetAsync<DocumentDto>(member, $"/api/belgeler/{doc.Id}")).Version;

            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherMember, HttpMethod.Delete, $"/api/belgeler/{doc.Id}?surum={v}"));
            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Delete, $"/api/belgeler/{doc.Id}?surum={v}"));
            Assert.Equal(DocStatus.Sent, (await GetAsync<DocumentDto>(owner, $"/api/belgeler/{doc.Id}")).Status);
        }
    }

    [Theory]
    [InlineData(DocSource.Xml)]
    [InlineData(DocSource.Pdf)]
    public async Task IstemciXmlYaDaPdfKaynagiVeremez(DocSource source)
    {
        var (owner, member, companyId) = await SeedAsync();
        using (owner)
        using (member)
        {
            Assert.Equal(HttpStatusCode.BadRequest,
                await SendAsync(member, HttpMethod.Post, $"/api/firmalar/{companyId}/belgeler", new CreateDocumentRequest(Fields(), source, false)));
        }
    }

    private static async Task<HttpResponseMessage> PutImageAsync(HttpClient client, Guid id, uint version, byte[] data, string type = "image/jpeg")
    {
        using var content = new ByteArrayContent(data);
        content.Headers.ContentType = new System.Net.Http.Headers.MediaTypeHeaderValue(type);
        return await client.PutAsync(new Uri($"/api/belgeler/{id}/gorsel?surum={version}", UriKind.Relative), content, TestContext.Current.CancellationToken);
    }

    [Fact]
    public async Task GoruntuYuklenirMetaVeriAtilirMusavirGorur()
    {
        var (owner, member, companyId) = await SeedAsync();
        using (owner)
        using (member)
        {
            var doc = await PostAsync<CreatedResponse>(member, $"/api/firmalar/{companyId}/belgeler", new CreateDocumentRequest(Fields(), DocSource.Ocr, true));
            var v = (await GetAsync<DocumentDto>(member, $"/api/belgeler/{doc.Id}")).Version;

            using (var put = await PutImageAsync(member, doc.Id, v, Mizan.Tests.Shared.TestJpeg.Make()))
                Assert.Equal(HttpStatusCode.OK, put.StatusCode);

            var seen = await GetAsync<DocumentDto>(owner, $"/api/belgeler/{doc.Id}");
            Assert.True(seen.HasImage);
            Assert.NotEqual(v, seen.Version);
            using var image = await owner.GetAsync(new Uri($"/api/belgeler/{doc.Id}/gorsel", UriKind.Relative), TestContext.Current.CancellationToken);
            Assert.Equal("image/jpeg", image.Content.Headers.ContentType?.MediaType);
            Assert.Equal(Mizan.Tests.Shared.TestJpeg.Make(withMetadata: false), await image.Content.ReadAsByteArrayAsync(TestContext.Current.CancellationToken));
        }
    }

    [Fact]
    public async Task GoruntuTuruBoyutuVeKiraciDenetlenir()
    {
        var (owner, member, companyId) = await SeedAsync();
        var (_, otherMember, _) = await SeedAsync();
        using (owner)
        using (member)
        using (otherMember)
        {
            var doc = await PostAsync<CreatedResponse>(member, $"/api/firmalar/{companyId}/belgeler", new CreateDocumentRequest(Fields(), DocSource.Ocr, false));
            var v = (await GetAsync<DocumentDto>(member, $"/api/belgeler/{doc.Id}")).Version;

            using (var r = await PutImageAsync(member, doc.Id, v, Mizan.Tests.Shared.TestJpeg.Make(), "image/svg+xml"))
                Assert.Equal(HttpStatusCode.UnsupportedMediaType, r.StatusCode);
            using (var r = await PutImageAsync(member, doc.Id, v, new byte[Mizan.Domain.Documents.JpegImage.MaxBytes + 1]))
                Assert.Equal(HttpStatusCode.RequestEntityTooLarge, r.StatusCode);
            using (var r = await PutImageAsync(member, doc.Id, v, "<svg onload=alert(1)>"u8.ToArray()))
                Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
            using (var r = await PutImageAsync(otherMember, doc.Id, v, Mizan.Tests.Shared.TestJpeg.Make()))
                Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
            using (var r = await PutImageAsync(member, doc.Id, v, Mizan.Tests.Shared.TestJpeg.Make()))
                Assert.Equal(HttpStatusCode.OK, r.StatusCode);
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherMember, HttpMethod.Get, $"/api/belgeler/{doc.Id}/gorsel"));
        }
    }

    [Fact]
    public async Task TopluOnayEskiSurumuAtlar()
    {
        var (owner, member, companyId) = await SeedAsync();
        using (owner)
        using (member)
        {
            var a = await PostAsync<CreatedResponse>(member, $"/api/firmalar/{companyId}/belgeler", new CreateDocumentRequest(Fields(), DocSource.Qr, true));
            var b = await PostAsync<CreatedResponse>(member, $"/api/firmalar/{companyId}/belgeler", new CreateDocumentRequest(Fields(), DocSource.Qr, true));
            var va = (await GetAsync<DocumentDto>(owner, $"/api/belgeler/{a.Id}")).Version;
            var vb = (await GetAsync<DocumentDto>(owner, $"/api/belgeler/{b.Id}")).Version;

            var result = await PostAsync<BulkApproval>(owner, $"/api/firmalar/{companyId}/kuyruk/onay",
                new BulkApproveRequest([new Pick(a.Id, va), new Pick(b.Id, vb + 1)]));

            Assert.Equal((1, 1), (result.Approved, result.Skipped));
        }
    }

    [Fact]
    public async Task MukellefKararVeremezKuyruguGoremez()
    {
        var (owner, member, companyId) = await SeedAsync();
        using (owner)
        using (member)
        {
            var doc = await PostAsync<CreatedResponse>(member, $"/api/firmalar/{companyId}/belgeler", new CreateDocumentRequest(Fields(), DocSource.Qr, true));
            var v = (await GetAsync<DocumentDto>(member, $"/api/belgeler/{doc.Id}")).Version;

            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(member, HttpMethod.Get, $"/api/firmalar/{companyId}/kuyruk"));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(member, HttpMethod.Post, $"/api/belgeler/{doc.Id}/onay", new VersionRequest(v)));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(member, HttpMethod.Post, $"/api/firmalar/{companyId}/kuyruk/onay",
                new BulkApproveRequest([new Pick(doc.Id, v)])));
            Assert.Equal(DocStatus.Sent, (await GetAsync<DocumentDto>(member, $"/api/belgeler/{doc.Id}")).Status);
        }
    }

    [Fact]
    public async Task BaskaBuronunMukellefiHicbirSeyGoremez()
    {
        var (owner, member, companyId) = await SeedAsync();
        var (_, otherMember, otherCompany) = await SeedAsync();
        using (owner)
        using (member)
        using (otherMember)
        {
            var doc = await PostAsync<CreatedResponse>(member, $"/api/firmalar/{companyId}/belgeler", new CreateDocumentRequest(Fields(), DocSource.Qr, false));
            var v = (await GetAsync<DocumentDto>(member, $"/api/belgeler/{doc.Id}")).Version;

            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherMember, HttpMethod.Get, $"/api/belgeler/{doc.Id}"));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherMember, HttpMethod.Get, $"/api/firmalar/{companyId}/belgeler"));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherMember, HttpMethod.Put, $"/api/belgeler/{doc.Id}", new UpdateDocumentRequest(Fields(1m), v)));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherMember, HttpMethod.Post, $"/api/belgeler/{doc.Id}/gonder", new VersionRequest(v)));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherMember, HttpMethod.Post, $"/api/firmalar/{companyId}/belgeler",
                new CreateDocumentRequest(Fields(), DocSource.Qr, true)));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherMember, HttpMethod.Post, $"/api/firmalar/{companyId}/davet", new { }));
            Assert.Empty(await GetAsync<List<DocumentDto>>(otherMember, $"/api/firmalar/{otherCompany}/belgeler"));
        }
    }

    [Fact]
    public async Task BaskaBuronunMusaviriKararVeremez()
    {
        var (owner, member, companyId) = await SeedAsync();
        var (otherOwner, otherMember, _) = await SeedAsync();
        using (owner)
        using (member)
        using (otherOwner)
        using (otherMember)
        {
            var doc = await PostAsync<CreatedResponse>(member, $"/api/firmalar/{companyId}/belgeler", new CreateDocumentRequest(Fields(), DocSource.Qr, true));
            var v = (await GetAsync<DocumentDto>(owner, $"/api/belgeler/{doc.Id}")).Version;

            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherOwner, HttpMethod.Get, $"/api/firmalar/{companyId}/kuyruk"));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherOwner, HttpMethod.Get, $"/api/belgeler/{doc.Id}"));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherOwner, HttpMethod.Post, $"/api/belgeler/{doc.Id}/onay", new VersionRequest(v)));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherOwner, HttpMethod.Post, $"/api/belgeler/{doc.Id}/soru", new NoteRequest("?", v)));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherOwner, HttpMethod.Post, $"/api/belgeler/{doc.Id}/ret", new NoteRequest("!", v)));
            Assert.Equal(HttpStatusCode.NotFound, await SendAsync(otherOwner, HttpMethod.Post, $"/api/firmalar/{companyId}/kuyruk/onay",
                new BulkApproveRequest([new Pick(doc.Id, v)])));
            Assert.Equal(DocStatus.Sent, (await GetAsync<DocumentDto>(owner, $"/api/belgeler/{doc.Id}")).Status);
        }
    }

    [Theory]
    [InlineData("\"type\":\"receipt, eInvoice\"", "\"source\":\"qr\"")]
    [InlineData("\"type\":1", "\"source\":\"qr\"")]
    [InlineData("\"type\":\"receipt\"", "\"source\":\"qr, ocr\"")]
    [InlineData("\"type\":\"Receipt\"", "\"source\":\"qr\"")]
    [InlineData("\"type\":\"invoice, freelance\"", "\"source\":\"qr\"")]
    public async Task TanimsizEnumBelgeAcmaz(string type, string source)
    {
        var (owner, member, companyId) = await SeedAsync();
        using (owner)
        using (member)
        {
            var json = $$"""{"document":{"direction":"purchase",{{type}},"payment":"card","category":"food","total":10},{{source}},"submit":true}""";
            using var content = new StringContent(json, System.Text.Encoding.UTF8, "application/json");
            using var r = await member.PostAsync(new Uri($"/api/firmalar/{companyId}/belgeler", UriKind.Relative), content, TestContext.Current.CancellationToken);

            Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
            Assert.Empty(await GetAsync<List<DocumentDto>>(member, $"/api/firmalar/{companyId}/belgeler"));
        }
    }

    [Fact]
    public async Task KuralIhlali400VeIletiTurkce()
    {
        var (owner, member, companyId) = await SeedAsync();
        using (owner)
        using (member)
        {
            var doc = await PostAsync<CreatedResponse>(member, $"/api/firmalar/{companyId}/belgeler", new CreateDocumentRequest(Fields(), DocSource.Qr, true));
            var v = (await GetAsync<DocumentDto>(owner, $"/api/belgeler/{doc.Id}")).Version;

            using var r = await owner.PostAsync(new Uri($"/api/belgeler/{doc.Id}/soru", UriKind.Relative),
                System.Net.Http.Json.JsonContent.Create(new NoteRequest("  ", v), options: Json), TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
            Assert.Equal("application/problem+json", r.Content.Headers.ContentType?.MediaType);

            // Gönderilmiş belge düzeltilemez; eski sürüm ezilmez.
            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Put, $"/api/belgeler/{doc.Id}", new UpdateDocumentRequest(Fields(1m), v)));
            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Post, $"/api/belgeler/{doc.Id}/gonder", new VersionRequest(v + 7)));
            // Tanımsız enum değeri ve sayı olarak enum kabul edilmez.
            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Get, $"/api/firmalar/{companyId}/belgeler?durum=yok"));
            Assert.Equal(HttpStatusCode.BadRequest, await SendAsync(member, HttpMethod.Get, $"/api/firmalar/{companyId}/belgeler?durum=3"));
        }
    }
}
