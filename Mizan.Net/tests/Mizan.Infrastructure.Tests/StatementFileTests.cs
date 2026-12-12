using System.IO.Compression;
using System.Text;
using Mizan.Domain;
using Mizan.Domain.Banking;
using Mizan.Domain.Exports;
using Mizan.Infrastructure.Banking;
using Mizan.Infrastructure.Exports;

namespace Mizan.Infrastructure.Tests;

// Ekstre dosyası: CSV (Windows-1254, ayraç, tırnak), .xlsx (paylaşılan metin, sayı, satır numarası), reddedilen biçimler, sıkıştırma bombası.
public class StatementFileTests
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static readonly string Csv =
        "Hesap: 123\r\n" +
        "İşlem Tarihi;Açıklama;Tutar;Bakiye\r\n" +
        "01.11.2026;\"GELEN EFT; ÇAĞRI ŞİMŞEK \"\"ÖZEL\"\"\";1.500,00;2.500,00\r\n" +
        "\r\n" +
        "02.11.2026;EFT ÜCRETİ;-8,50;2.491,50\r\n";

    [Fact]
    public void Windows1254CsvNoktaliVirgulVeTirnakOkunur()
    {
        var rows = StatementFile.Read(CodePagesEncodingProvider.Instance.GetEncoding(1254)!.GetBytes(Csv), Ct);

        Assert.Equal([1, 2, 3, 5], rows.Select(r => r.Number));
        Assert.Equal(["01.11.2026", "GELEN EFT; ÇAĞRI ŞİMŞEK \"ÖZEL\"", "1.500,00", "2.500,00"], rows[2].Cells);

        var parse = StatementTable.Parse(rows);
        Assert.Equal([1500m, -8.5m], parse.Rows.Select(r => r.Amount));
        Assert.Equal("GELEN EFT; ÇAĞRI ŞİMŞEK \"ÖZEL\"", parse.Rows[0].Description);
    }

    [Fact]
    public void Utf8BomluVirgulAyracliCsv()
    {
        var bytes = Encoding.UTF8.GetPreamble().Concat(Encoding.UTF8.GetBytes("Tarih,Açıklama,Borç,Alacak\n2026-11-03,Kira,15000,\n")).ToArray();
        var parse = StatementTable.Parse(StatementFile.Read(bytes, Ct));
        Assert.Equal(-15000m, Assert.Single(parse.Rows).Amount);
    }

    [Fact]
    public void XlsxPaylasilmayanVeSayiHucreleriOkunur()
    {
        var table = new ExportTable(["Tarih", "Açıklama", "Tutar"],
        [
            [new ExportCell("01.11.2026"), new ExportCell("=HYPERLINK(\"x\")"), new ExportCell("", -1234.56m)],
            [new ExportCell("46328"), new ExportCell("POS"), new ExportCell("", 99.9m)],
        ]);
        var rows = StatementFile.Read(XlsxWriter.Write(table), Ct);
        Assert.Equal(["Tarih", "Açıklama", "Tutar"], rows[0].Cells);
        Assert.Equal(["01.11.2026", "=HYPERLINK(\"x\")", "-1234,56"], rows[1].Cells);

        var parse = StatementTable.Parse(rows);
        Assert.Equal([(new DateOnly(2026, 11, 1), -1234.56m), (new DateOnly(2026, 11, 2), 99.9m)], parse.Rows.Select(r => (r.Date, r.Amount)));
        Assert.Equal([2, 3], parse.Rows.Select(r => r.Number));
    }

    [Fact]
    public void XlsxPaylasilanMetinBosHucreVeSeyrekSatir()
    {
        var bytes = Zip(
            ("xl/workbook.xml", """<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="A" sheetId="1" r:id="rId1"/></sheets></workbook>"""),
            ("xl/_rels/workbook.xml.rels", """<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="x" Target="worksheets/hareket.xml"/></Relationships>"""),
            ("xl/sharedStrings.xml", """<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><si><t>Tarih</t></si><si><r><t>Açık</t></r><r><t>lama</t></r><rPh><t>X</t></rPh></si><si><t>Tutar</t></si><si><t>KİRA</t></si></sst>"""),
            ("xl/worksheets/hareket.xml", """<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData><row r="3"><c r="A3" t="s"><v>0</v></c><c r="B3" t="s"><v>1</v></c><c r="D3" t="s"><v>2</v></c></row><row r="7"><c r="A7" t="s"/><c r="A7"><v>46328</v></c><c r="B7" t="s"><v>3</v></c><c r="D7"><v>-15000</v></c></row></sheetData></worksheet>"""));

        var rows = StatementFile.Read(bytes, Ct);
        Assert.Equal([3, 7], rows.Select(r => r.Number));
        Assert.Equal(["Tarih", "Açıklama", "", "Tutar"], rows[0].Cells);
        var line = Assert.Single(StatementTable.Parse(rows).Rows);
        Assert.Equal((7, "KİRA", -15000m), (line.Number, line.Description, line.Amount));
    }

    [Fact]
    public void XlsxDtdReddedilir()
    {
        var bytes = Zip(("xl/worksheets/sheet1.xml", """<!DOCTYPE x [<!ENTITY a "aaaa">]><worksheet><sheetData><row r="1"><c t="str"><v>&a;</v></c></row></sheetData></worksheet>"""));
        Assert.Throws<DomainException>(() => StatementFile.Read(bytes, Ct));
    }

    [Fact]
    public void SikistirmaBombasiReddedilir()
    {
        // ~40 MB tekrar eden metin birkaç yüz KB'a sıkışır; açılırken sınırda durur.
        using var ms = new MemoryStream();
        using (var zip = new ZipArchive(ms, ZipArchiveMode.Create, leaveOpen: true))
        {
            using var s = zip.CreateEntry("xl/worksheets/sheet1.xml", CompressionLevel.SmallestSize).Open();
            var chunk = Encoding.ASCII.GetBytes(new string(' ', 1024 * 1024));
            for (var i = 0; i < 40; i++) s.Write(chunk);
        }
        Assert.True(ms.Length < StatementFile.MaxBytes);
        var ex = Assert.Throws<DomainException>(() => StatementFile.Read(ms.ToArray(), Ct));
        Assert.Contains("çok büyük", ex.Message, StringComparison.Ordinal);
    }

    [Fact]
    public void XlsxParcaliSatirIciMetinDogrusalKalir()
    {
        // Tek hücrede 4096 karakter ve ardından 300 bin küçük <t> parçası: her parçada hücreyi yeniden kurmak
        // (karesel) gigabaytlarca ayırma yapardı. Hücre 4096'da kesilir, ayırma dosya boyutuyla orantılı kalır.
        var xml = new StringBuilder("""<worksheet><sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>""")
            .Append('x', 4096).Append("</t>");
        for (var i = 0; i < 300_000; i++) xml.Append("<t>a</t>");
        xml.Append("</is></c></row></sheetData></worksheet>");
        var bytes = Zip(("xl/worksheets/sheet1.xml", xml.ToString()));
        Assert.True(bytes.Length < StatementFile.MaxBytes);

        var before = GC.GetAllocatedBytesForCurrentThread();
        var rows = StatementFile.Read(bytes, Ct);
        var allocated = GC.GetAllocatedBytesForCurrentThread() - before;

        Assert.Equal(new string('x', 4096), Assert.Single(Assert.Single(rows).Cells));
        Assert.True(allocated < 200L * 1024 * 1024, $"{allocated / (1024 * 1024)} MB ayrıldı");
    }

    [Fact]
    public void XlsxOkumasiIptalEdilir()
    {
        var bytes = XlsxWriter.Write(new ExportTable(["Tarih", "Tutar"], [[new ExportCell("01.11.2026"), new ExportCell("", -1m)]]));
        using var cts = new CancellationTokenSource();
        cts.Cancel();
        Assert.ThrowsAny<OperationCanceledException>(() => StatementFile.Read(bytes, cts.Token));
    }

    [Theory]
    [InlineData(new byte[] { 0xD0, 0xCF, 0x11, 0xE0, 0, 0 }, ".xls")]
    [InlineData(new byte[] { 0x25, 0x50, 0x44, 0x46, 0x2D }, "PDF")]
    [InlineData(new byte[] { 0x20, 0x3C, 0x68, 0x74, 0x6D, 0x6C, 0x3E }, "web sayfası")]
    [InlineData(new byte[] { 0x50, 0x4B, 0x03, 0x04, 0, 0 }, "bozuk")]
    public void DesteklenmeyenBicimAnlasilirHata(byte[] data, string expected)
    {
        var ex = Assert.Throws<DomainException>(() => StatementFile.Read(data, Ct));
        Assert.Contains(expected, ex.Message, StringComparison.Ordinal);
    }

    [Fact]
    public void BosVeBuyukDosyaReddedilir()
    {
        Assert.Throws<DomainException>(() => StatementFile.Read([], Ct));
        Assert.Throws<DomainException>(() => StatementFile.Read(new byte[StatementFile.MaxBytes + 1], Ct));
    }

    private static byte[] Zip(params (string Name, string Content)[] parts)
    {
        using var ms = new MemoryStream();
        using (var zip = new ZipArchive(ms, ZipArchiveMode.Create, leaveOpen: true))
            foreach (var (name, content) in parts)
            {
                using var s = zip.CreateEntry(name).Open();
                s.Write(Encoding.UTF8.GetBytes(content));
            }
        return ms.ToArray();
    }
}
