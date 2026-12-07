using Mizan.Domain.Documents;
using Mizan.Web.Documents;

namespace Mizan.Web.Tests;

// Formdaki tutarlar Türkçe biçimde; makine kültürüne bırakılmaz, belirsiz yazım reddedilir.
public class MemberDocumentFormTests
{
    [Theory]
    [InlineData("1.234,56", "1234.56")]
    [InlineData("1234,56", "1234.56")]
    [InlineData("1234", "1234")]
    [InlineData("1.000", "1000")]
    [InlineData("12.345.678,9", "12345678.9")]
    [InlineData(" ₺ 1.180,00 ", "1180.00")]
    [InlineData("0,5", "0.5")]
    public void TurkceTutarOkunur(string text, string expected)
    {
        Assert.True(MemberDocumentForm.TryParseAmount(text, out var value));
        Assert.Equal(decimal.Parse(expected, System.Globalization.CultureInfo.InvariantCulture), value);
    }

    [Theory]
    [InlineData("12.5")]
    [InlineData("1.23")]
    [InlineData("1234.56")]
    [InlineData("1,234")]
    [InlineData("-5")]
    [InlineData("1e3")]
    [InlineData("12,345,6")]
    public void BelirsizYaDaGecersizTutarReddedilir(string text) =>
        Assert.False(MemberDocumentForm.TryParseAmount(text, out _));

    [Fact]
    public void BosTutarYoktur()
    {
        Assert.True(MemberDocumentForm.TryParseAmount("  ", out var value));
        Assert.Null(value);
    }

    [Fact]
    public void TutarTurkceYazilir() => Assert.Equal("1.234,50", MemberDocumentForm.Format(1234.5m));

    private static Document ReadDoc() => Document.Create(Guid.Empty, Guid.CreateVersion7(), DocSource.Ocr,
        new DocumentData(Direction.Purchase, DocType.Receipt, "PETROL OFİSİ", "1234567890", null, "F-1", null, null,
            new DateOnly(2026, 12, 3), [new VatLine(20, 1000m, 200m)], 1200m, Payment.Card, Category.Fuel,
            ["seller", "taxId", "date", "total", "lines"]),
        new DateTimeOffset(2026, 12, 7, 9, 0, 0, TimeSpan.FromHours(3)));

    [Fact]
    public void DokunulmayanAlaninEminOlunmayanIsaretiKalir()
    {
        var doc = ReadDoc();
        var form = MemberDocumentForm.From(doc, 1);
        form.Pad();

        var data = form.ToData(doc, []);

        Assert.NotNull(data);
        Assert.Equal(["date", "lines", "seller", "taxId", "total"], data.Uncertain);
    }

    [Fact]
    public void DegistirilenAlaninIsaretiKalkar()
    {
        var doc = ReadDoc();
        var form = MemberDocumentForm.From(doc, 1);
        form.Pad();
        form.PartyName = "Petrol Ofisi A.Ş.";
        form.Date = "2026-12-04";
        form.Lines[0].Base = "1.100,00";
        form.Lines[0].Vat = "220,00";

        var data = form.ToData(doc, []);

        Assert.NotNull(data);
        Assert.Equal(["taxId", "total"], data.Uncertain);
    }

    [Fact]
    public void SatirlardanHesaplananToplamOnaySayilmaz()
    {
        var doc = ReadDoc();
        var form = MemberDocumentForm.From(doc, 1);
        form.Pad();
        form.Total = "";
        form.Lines[0].Base = "1.100,00";
        form.Lines[0].Vat = "";

        var data = form.ToData(doc, []);

        Assert.NotNull(data);
        Assert.Equal(1320m, data.Total);
        Assert.Contains("total", data.Uncertain!);
        Assert.DoesNotContain("lines", data.Uncertain!);
    }

    [Fact]
    public void YeniBelgedeIsaretYok()
    {
        var form = MemberDocumentForm.New(Guid.CreateVersion7());
        form.Pad();
        form.Total = "100";

        Assert.Empty(form.ToData(null, [])!.Uncertain!);
        Assert.Equal(Confidence.None, MemberDocumentForm.ConfidenceOf(null, "total"));
    }
}
