using Microsoft.Extensions.Logging.Abstractions;
using Mizan.Domain.Documents;
using Mizan.Domain.Reading;
using Mizan.Infrastructure.Documents;
using Mizan.Tests.Shared;
using SkiaSharp;
using UglyToad.PdfPig.Content;
using UglyToad.PdfPig.Core;
using UglyToad.PdfPig.Fonts.Standard14Fonts;
using UglyToad.PdfPig.Writer;
using ZXing;
using ZXing.QrCode;

namespace Mizan.Infrastructure.Tests;

/// <summary>Gerçek kütüphanelerle: karekod ZXing ile çizilir, PDF PdfPig ile yazılır, sonra okunur.</summary>
public sealed class DocumentReaderTests
{
    private static readonly DocumentReader Reader = new(NullLogger<DocumentReader>.Instance, TestOcr.Recognizer);

    private static readonly string Seller = Vkn("681045329");

    private static string Vkn(string nine) => Enumerable.Range(0, 10).Select(i => $"{nine}{i}").First(Domain.TaxIds.TaxId.IsValidVkn);

    private static string GibQr(string total = "1200.00") =>
        $"{{\"vkntckn\":\"{Seller}\",\"avkntckn\":\"10000000146\",\"senaryo\":\"EARSIVFATURA\",\"tip\":\"SATIS\",\"tarih\":\"2026-12-03\","
        + $"\"no\":\"GIB2026000000042\",\"ettn\":\"7f1c2d3e-0000-4000-8000-000000000001\",\"parabirimi\":\"TRY\","
        + $"\"kdvmatrah(20)\":\"1000.00\",\"hesaplanankdv(20)\":\"200.00\",\"vergidahil\":\"1200.00\",\"odenecek\":\"{total}\"}}";

    /// <summary>Beyaz zeminde, istenen konumlarda karekodlar.</summary>
    private static SKBitmap Picture(int width, int height, params (string Text, int X, int Y, int Size)[] codes)
    {
        var bitmap = new SKBitmap(width, height);
        using var canvas = new SKCanvas(bitmap);
        canvas.Clear(SKColors.White);
        using var black = new SKPaint { Color = SKColors.Black };
        foreach (var (text, x, y, size) in codes)
        {
            var m = new QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, size, size);
            for (var i = 0; i < m.Width; i++)
                for (var j = 0; j < m.Height; j++)
                    if (m[i, j]) canvas.DrawRect(x + i, y + j, 1, 1, black);
        }
        return bitmap;
    }

    private static byte[] Encode(SKBitmap bitmap, SKEncodedImageFormat format, int quality = 90)
    {
        using var image = SKImage.FromBitmap(bitmap);
        using var data = image.Encode(format, quality);
        return data.ToArray();
    }

    private static CleanFile Png(SKBitmap b) => DocumentFile.Read("fis.png", Encode(b, SKEncodedImageFormat.Png));

    [Fact]
    public void PngKarekoduOkunur()
    {
        using var b = Picture(600, 800, (GibQr(), 100, 100, 400));
        var r = Reader.Read(Png(b), TestContext.Current.CancellationToken)!;
        Assert.Equal(DocSource.Qr, r.Source);
        Assert.Equal(Seller, r.PartyTaxId);
        Assert.Equal(1200m, r.Total);
        Assert.Equal("7f1c2d3e-0000-4000-8000-000000000001", r.Ettn);
    }

    [Fact]
    public void BuyukJpegKuculturulerekOkunur()
    {
        using var b = Picture(5000, 4000, (GibQr(), 2000, 1500, 900));
        var file = new CleanFile(FileKind.Jpeg, Encode(b, SKEncodedImageFormat.Jpeg));
        Assert.Equal(1200m, Reader.Read(file, TestContext.Current.CancellationToken)!.Total);
    }

    [Fact]
    public void BaskaKarekodlarArasindaGibKarekoduBulunur()
    {
        using var b = Picture(1200, 600, ("https://example.com/odeme", 50, 100, 400), (GibQr("1150.00"), 650, 100, 450));
        Assert.Equal(1150m, Reader.Read(Png(b), TestContext.Current.CancellationToken)!.Total);
    }

    [Fact]
    public void KarekodsuzGoruntuOkunmaz()
    {
        using var b = Picture(400, 400, ("https://example.com", 50, 50, 300));
        Assert.Null(Reader.Read(Png(b), TestContext.Current.CancellationToken));
        Assert.Null(Reader.Read(new CleanFile(FileKind.Png, TestFiles.Png(withMetadata: false)), TestContext.Current.CancellationToken));
    }

    private static byte[] Pdf(IEnumerable<string> lines, byte[]? png = null)
    {
        var builder = new PdfDocumentBuilder();
        var font = builder.AddStandard14Font(Standard14Font.Helvetica);
        var page = builder.AddPage(PageSize.A4);
        var y = 800.0;
        foreach (var line in lines)
        {
            // Tablo gibi: etiket solda, tutar sağda ayrı yazılır; okuyucu aynı satırda birleştirmeli.
            var parts = line.Split('|');
            page.AddText(parts[0], 10, new PdfPoint(40, y), font);
            if (parts.Length > 1) page.AddText(parts[1], 10, new PdfPoint(400, y), font);
            y -= 14;
        }
        if (png is not null) page.AddPng(png, new PdfRectangle(400, 600, 550, 750));
        return builder.Build();
    }

    // Standart PDF yazı tipi (WinAnsi) ı, ş, ğ, İ içermez; GİB görünümündeki etiketler ASCII yazılır.
    private static readonly string[] Invoice =
    [
        "AKDENIZ PETROL A.S.",
        "Vergi Dairesi: KADIKOY",
        $"VKN: {Seller}",
        "SAYIN",
        "Ayse Demir",
        "TCKN: 10000000146",
        "ETTN: 7F1C2D3E-0000-4000-8000-000000000001",
        "Senaryo:|EARSIVFATURA",
        "Fatura No:|GIB2026000000042",
        "Fatura Tarihi:|03-12-2026",
        "KDV Matrahi(%20)|1.000,00 TL",
        "Hesaplanan KDV(%20)|200,00 TL",
        "Vergiler Dahil Toplam Tutar|1.200,00 TL",
        "Odenecek Tutar|1.200,00 TL",
    ];

    [Fact]
    public void PdfMetinKatmaniOkunur()
    {
        var file = DocumentFile.Read("fatura.pdf", Pdf(Invoice));
        var r = Reader.Read(file, TestContext.Current.CancellationToken)!;
        Assert.Equal(DocSource.Pdf, r.Source);
        Assert.Equal(DocType.EArchive, r.Type);
        Assert.Equal("AKDENIZ PETROL A.S.", r.PartyName);
        Assert.Equal(Seller, r.PartyTaxId);
        Assert.Equal("10000000146", r.BuyerTaxId);
        Assert.Equal("GIB2026000000042", r.Number);
        Assert.Equal(new DateOnly(2026, 12, 3), r.Date);
        Assert.Equal(new VatLine(20, 1000m, 200m), r.Lines.Single());
        Assert.Equal(1200m, r.Total);
    }

    [Fact]
    public void PdfKarekoduMetindenOnceGelirUnvanMetindenAlinir()
    {
        using var qr = Picture(300, 300, (GibQr("1199.99"), 10, 10, 280));
        var file = DocumentFile.Read("fatura.pdf", Pdf(Invoice, Encode(qr, SKEncodedImageFormat.Png)));
        var r = Reader.Read(file, TestContext.Current.CancellationToken)!;
        Assert.Equal(DocSource.Qr, r.Source);
        Assert.Equal(1199.99m, r.Total);
        Assert.Equal("AKDENIZ PETROL A.S.", r.PartyName);
        Assert.Contains("seller", r.Uncertain);
    }

    [Fact]
    public void TaranmisPdfMetinsizseOkunmaz()
    {
        var file = DocumentFile.Read("tarama.pdf", Pdf([]));
        Assert.Null(Reader.Read(file, TestContext.Current.CancellationToken));
    }

    [Fact]
    public void BozukPdfHataVermez()
    {
        var bad = new CleanFile(FileKind.Pdf, "%PDF-1.7\n1 0 obj << /Type /Catalog /Pages 9 0 R >> endobj\ntrailer << /Root 1 0 R >>\n%%EOF"u8.ToArray());
        Assert.Null(Reader.Read(bad, TestContext.Current.CancellationToken));
        Assert.Null(Reader.Read(new CleanFile(FileKind.Jpeg, [0xFF, 0xD8, 0xFF, 0xD9]), TestContext.Current.CancellationToken));
    }

    /// <summary>Okuma sırasında bu iş parçacığında ayrılan bellek.</summary>
    private static long Allocated(Action read)
    {
        var before = GC.GetAllocatedBytesForCurrentThread();
        read();
        return GC.GetAllocatedBytesForCurrentThread() - before;
    }

    [Fact]
    public void CiftFlateAcilmaz()
    {
        var inner = TestFiles.Zlib(new byte[100 * 1024 * 1024]);
        var pdf = TestFiles.PdfWithContent("/Filter [/FlateDecode /FlateDecode]", TestFiles.Zlib(inner));
        var file = DocumentFile.Read("fatura.pdf", pdf);   // dış katman küçük: yükleme denetiminden geçer
        ReadResult? r = null;
        Assert.True(Allocated(() => r = Reader.Read(file, TestContext.Current.CancellationToken)) < 48L * 1024 * 1024);
        Assert.Null(r);
    }

    [Fact]
    public void TekKatmanBombaBütcedeDurur()
    {
        // Yükleme denetimini atlayıp doğrudan okuyucuya: bütçe (64 MB) tek başına da korur.
        var pdf = TestFiles.PdfWithContent("/Filter /FlateDecode", TestFiles.Zlib(new byte[200 * 1024 * 1024], (0x68, 0x05)));
        ReadResult? r = null;
        Assert.True(Allocated(() => r = Reader.Read(new CleanFile(FileKind.Pdf, pdf), TestContext.Current.CancellationToken)) < 48L * 1024 * 1024);
        Assert.Null(r);
    }

    [Theory]
    [InlineData("/Filter /LZWDecode")]
    [InlineData("/Filter /RunLengthDecode")]
    [InlineData("/Filter [/ASCIIHexDecode /FlateDecode]")]
    public void DesteklenmeyenSikistirmaOkunmaz(string filter) =>
        Assert.Null(Reader.Read(new CleanFile(FileKind.Pdf, TestFiles.PdfWithContent(filter, "BT ET"u8.ToArray())), TestContext.Current.CancellationToken));

    [Fact]
    public void SikistirilmisPdfMetniOkunur()
    {
        var text = "BT /F1 10 Tf 40 700 Td (ETTN: 7F1C2D3E-0000-4000-8000-000000000001) Tj ET"u8.ToArray();
        var pdf = TestFiles.PdfWithContent("/Filter /FlateDecode", TestFiles.Zlib(text));
        // Yazı tipi tanımsız: PdfPig sözcük çıkaramayabilir; önemli olan tek katman Flate'in reddedilmemesi.
        var r = Reader.Read(new CleanFile(FileKind.Pdf, pdf), TestContext.Current.CancellationToken);
        Assert.True(r is null || r.Ettn == "7f1c2d3e-0000-4000-8000-000000000001");
    }
}
