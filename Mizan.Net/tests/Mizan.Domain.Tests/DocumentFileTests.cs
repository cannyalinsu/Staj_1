using System.Text;
using Mizan.Domain.Documents;
using Mizan.Tests.Shared;

namespace Mizan.Domain.Tests;

// Web'den yüklenen belge dosyası: uzantı ve içerik aynı türü göstermeli, içerik türün yapısına uymalı.
public class DocumentFileTests
{
    private static string Error(string name, byte[] data) =>
        Assert.Throws<DomainException>(() => DocumentFile.Read(name, data)).Message;

    [Fact]
    public void DortTurKabulEdilir()
    {
        Assert.Equal(FileKind.Jpeg, DocumentFile.Read("fis.JPG", TestJpeg.Make()).Kind);
        Assert.Equal(FileKind.Jpeg, DocumentFile.Read("fis.jpeg", TestJpeg.Make()).Kind);
        Assert.Equal(FileKind.Png, DocumentFile.Read("fis.png", TestFiles.Png()).Kind);
        Assert.Equal(FileKind.Pdf, DocumentFile.Read("fatura.pdf", TestFiles.Pdf()).Kind);
        Assert.Equal(FileKind.Xml, DocumentFile.Read("fatura.xml", TestFiles.Ubl()).Kind);
    }

    [Fact]
    public void GoruntuMetaVerisiAtilir()
    {
        var png = DocumentFile.Read("fis.png", TestFiles.Png()).Data;
        Assert.Equal(TestFiles.Png(withMetadata: false), png);
        Assert.DoesNotContain("GPS", Encoding.ASCII.GetString(png), StringComparison.Ordinal);

        Assert.Equal(TestJpeg.Make(withMetadata: false), DocumentFile.Read("fis.jpg", TestJpeg.Make()).Data);
    }

    [Fact]
    public void UzantiIcerikleUyusmazsaReddedilir()
    {
        Assert.Contains("geçerli bir PNG değil", Error("fis.png", TestJpeg.Make()), StringComparison.Ordinal);
        Assert.Contains("geçerli bir JPEG değil", Error("fis.jpg", TestFiles.Png()), StringComparison.Ordinal);
        Assert.Contains("geçerli bir PDF değil", Error("fatura.pdf", TestFiles.Ubl()), StringComparison.Ordinal);
        Assert.Contains("UBL-TR", Error("fatura.xml", TestFiles.Pdf()), StringComparison.Ordinal);
    }

    [Theory]
    [InlineData("fis.html")]
    [InlineData("fis.svg")]
    [InlineData("fis.exe")]
    [InlineData("fis")]
    [InlineData("fis.pdf.exe")]
    public void BaskaUzantiReddedilir(string name) =>
        Assert.Equal("Yalnız JPEG, PNG, PDF ya da XML dosyası yüklenebilir.", Error(name, TestFiles.Pdf()));

    [Fact]
    public void BosYaDaBuyukDosyaReddedilir()
    {
        Assert.Equal("Dosya boş.", Error("fis.jpg", []));
        Assert.Equal("JPEG en çok 2 MB olabilir.", Error("fis.jpg", new byte[DocumentFile.MaxImageBytes + 1]));
        Assert.Equal("PNG en çok 2 MB olabilir.", Error("fis.png", new byte[DocumentFile.MaxImageBytes + 1]));
        Assert.Equal("PDF en çok 5 MB olabilir.", Error("f.pdf", new byte[DocumentFile.MaxPdfBytes + 1]));
        Assert.Equal("XML en çok 2 MB olabilir.", Error("f.xml", new byte[DocumentFile.MaxXmlBytes + 1]));
    }

    [Fact]
    public void BozukPngReddedilir()
    {
        var png = TestFiles.Png(withMetadata: false);
        var badCrc = png.ToArray();
        badCrc[^20] ^= 0xFF;                                                            // IDAT verisi bozuldu
        Assert.Null(PngImage.Clean(badCrc));
        Assert.Null(PngImage.Clean(png.AsSpan(..^12)));                                  // IEND yok
        Assert.Null(PngImage.Clean([.. png, .. "<script>alert(1)</script>"u8.ToArray()]));   // IEND'den sonra veri
        Assert.Null(PngImage.Clean([.. png[..33], .. TestFiles.Chunk("IEND", [])]));    // görüntü verisi yok
        Assert.Null(PngImage.Clean([.. png[..8], .. TestFiles.Chunk("IDAT", [1]), .. png[8..]]));   // IHDR önce değil
        Assert.Null(PngImage.Clean([.. png[..33], .. TestFiles.Chunk("ABCD", [1]), .. png[33..]]));   // bilinmeyen zorunlu parça

        byte[] huge = [0, 0, 0x30, 0x00, 0, 0, 0, 2, 8, 0, 0, 0, 0];                     // 12288 piksel genişlik
        Assert.Null(PngImage.Clean([.. png[..8], .. TestFiles.Chunk("IHDR", huge), .. png[33..]]));
    }

    [Fact]
    public void BozukPdfReddedilir()
    {
        var pdf = TestFiles.Pdf();
        Assert.Null(PdfFile.Check(pdf.AsSpan(..^7)));                                    // %%EOF yok
        Assert.Null(PdfFile.Check("%PDF-x.4 ...........%%EOF"u8));
        Assert.Null(PdfFile.Check([.. " "u8.ToArray(), .. pdf]));                         // başta başka veri
        Assert.Null(PdfFile.Check([.. pdf, .. new byte[2048]]));                         // sonda 1 KB'tan fazla veri
    }

    [Theory]
    [InlineData("/OpenAction << /S /JavaScript /JS (app.alert(1)) >>")]
    [InlineData("/OpenAction << /S /Launch /F (cmd.exe) >>")]
    [InlineData("/Names << /EmbeddedFiles 5 0 R >>")]
    [InlineData("/OpenAction << /S /J#61vaScript /JS (x) >>")]                            // #61 = 'a'
    [InlineData("/AcroForm << /XFA 6 0 R >>")]
    [InlineData("/AA << /O << /S /GoToR /F (x.pdf) >> >>")]
    public void BetikliPdfReddedilir(string extra) =>
        Assert.Contains("betik", Error("fatura.pdf", TestFiles.Pdf(extra)), StringComparison.Ordinal);

    [Fact]
    public void PngdeOzelVeBilinmeyenParcalarAtilir()
    {
        var clean = TestFiles.Png(withMetadata: false);
        byte[] tagged =
        [
            .. clean[..33],
            .. TestFiles.Chunk("prVt", "TCKN 12345678901 Ahmet Yilmaz"u8.ToArray()),
            .. TestFiles.Chunk("iCCP", "profil\0\0x"u8.ToArray()),
            .. TestFiles.Chunk("gAMA", [0, 0, 0xB1, 0x8F]),
            .. clean[33..],
        ];

        var result = DocumentFile.Read("fis.png", tagged).Data;

        Assert.DoesNotContain("TCKN", Encoding.ASCII.GetString(result), StringComparison.Ordinal);
        Assert.Equal([.. clean[..33], .. TestFiles.Chunk("gAMA", [0, 0, 0xB1, 0x8F]), .. clean[33..]], result);
    }

    [Fact]
    public void SikistirilmisAkistakiBetikDeBulunur()
    {
        using var packed = new MemoryStream();
        using (var z = new System.IO.Compression.ZLibStream(packed, System.IO.Compression.CompressionLevel.Optimal, leaveOpen: true))
            z.Write("4 0 obj << /S /JavaScript /JS (app.alert(1)) >> endobj"u8);
        var head = Encoding.ASCII.GetBytes("%PDF-1.5\n5 0 obj << /Type /ObjStm /Filter /FlateDecode >>\nstream\r\n");
        byte[] pdf = [.. head, .. packed.ToArray(), .. "\nendstream\nendobj\n"u8.ToArray(), .. TestFiles.Pdf()[9..]];

        Assert.True(PdfFile.HasActiveContent(pdf));
        Assert.Contains("betik", Error("fatura.pdf", pdf), StringComparison.Ordinal);

        using var plain = new MemoryStream();
        using (var z = new System.IO.Compression.ZLibStream(plain, System.IO.Compression.CompressionLevel.Optimal, leaveOpen: true))
            z.Write("BT /F1 12 Tf (Toplam 1.200,00) Tj ET"u8);
        Assert.False(PdfFile.HasActiveContent([.. head, .. plain.ToArray(), .. "\nendstream\n"u8.ToArray()]));
    }

    [Fact]
    public void SikistirmaBombasiReddedilir()
    {
        using var packed = new MemoryStream();
        using (var z = new System.IO.Compression.ZLibStream(packed, System.IO.Compression.CompressionLevel.SmallestSize, leaveOpen: true))
            z.Write(new byte[PdfFile.MaxInflatedBytes + 1]);
        byte[] pdf = [.. "%PDF-1.5\n1 0 obj << >>\nstream\n"u8.ToArray(), .. packed.ToArray(), .. "\nendstream\n%%EOF"u8.ToArray()];

        Assert.True(PdfFile.HasActiveContent(pdf));
    }

    [Fact]
    public void ZararsizPdfAdlariGecer()
    {
        Assert.False(PdfFile.HasActiveContent(TestFiles.Pdf("/OpenAction [3 0 R /Fit] /JSON (x) /Lang (tr)")));
    }

    [Fact]
    public void XmlDisVarlikVeBozuklukReddedilir()
    {
        var xxe = Encoding.UTF8.GetBytes("""
            <?xml version="1.0"?>
            <!DOCTYPE Invoice [<!ENTITY x SYSTEM "file:///etc/passwd">]>
            <Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2">&x;</Invoice>
            """);
        Assert.Null(XmlFile.Check(xxe));
        Assert.Null(XmlFile.Check(TestFiles.Ubl().AsSpan(..^5)));                          // yarım
        Assert.Null(XmlFile.Check("<Invoice>x</Invoice>"u8));                              // ad alanı yok
        Assert.Null(XmlFile.Check("""<CreditNote xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"/>"""u8));
        Assert.NotNull(XmlFile.Check(TestFiles.Ubl("<!-- yorum --><cbc:ID>1</cbc:ID>")));
    }

    [Fact]
    public void FarkliZlibBaslikliSikistirmaBombasiReddedilir()
    {
        // 0x68: 16 KB pencereli, geçerli zlib başlığı; yalnız 0x78'e bakan tarayıcıdan kaçardı.
        var bomb = TestFiles.PdfWithContent("/Filter /FlateDecode", TestFiles.Zlib(new byte[40 * 1024 * 1024], (0x68, 0x05)));
        Assert.Throws<DomainException>(() => DocumentFile.Read("fatura.pdf", bomb));
    }
}
