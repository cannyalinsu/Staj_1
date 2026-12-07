using System.Globalization;
using System.IO.Compression;
using System.Security;
using System.Text;
using Mizan.Domain.Exports;

namespace Mizan.Infrastructure.Exports;

/// <summary>
/// Tek sayfalık .xlsx (Office Open XML) yazar; dış kütüphane yok. Metin her zaman satır içi metin (inlineStr) olarak
/// yazılır: hücre formül olamaz, "=" ile başlayan açıklama da düz metindir. Tutar sayı hücresidir.
/// </summary>
public static class XlsxWriter
{
    private const int MaxRows = 1_048_576;

    public static byte[] Write(ExportTable table, string sheetName = "Sayfa1")
    {
        ArgumentNullException.ThrowIfNull(table);
        var rows = (table.Header is null ? 0 : 1) + table.Rows.Count;
        if (rows > MaxRows) throw new InvalidOperationException("Excel sayfasına sığmayacak kadar çok satır.");

        using var ms = new MemoryStream();
        using (var zip = new ZipArchive(ms, ZipArchiveMode.Create, leaveOpen: true))
        {
            Add(zip, "[Content_Types].xml", ContentTypes);
            Add(zip, "_rels/.rels", RootRels);
            Add(zip, "xl/workbook.xml", Workbook(sheetName));
            Add(zip, "xl/_rels/workbook.xml.rels", WorkbookRels);
            Add(zip, "xl/styles.xml", Styles);
            Add(zip, "xl/worksheets/sheet1.xml", Sheet(table));
        }
        return ms.ToArray();
    }

    private static void Add(ZipArchive zip, string name, string content)
    {
        var entry = zip.CreateEntry(name, CompressionLevel.Optimal);
        entry.LastWriteTime = new DateTimeOffset(2026, 1, 1, 0, 0, 0, TimeSpan.Zero); // aynı içerik aynı dosya
        using var stream = entry.Open();
        var bytes = new UTF8Encoding(false).GetBytes(content);
        stream.Write(bytes);
    }

    private static string Sheet(ExportTable table)
    {
        var sb = new StringBuilder();
        sb.Append("""<?xml version="1.0" encoding="UTF-8" standalone="yes"?>""")
          .Append("""<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>""");
        var r = 0;
        if (table.Header is not null)
        {
            r++;
            sb.Append("<row r=\"").Append(r).Append("\">");
            for (var c = 0; c < table.Header.Count; c++) Text(sb, Ref(c, r), table.Header[c], style: 2);
            sb.Append("</row>");
        }
        foreach (var row in table.Rows)
        {
            r++;
            sb.Append("<row r=\"").Append(r).Append("\">");
            for (var c = 0; c < row.Count; c++)
            {
                var cell = row[c];
                if (cell.Number is { } n)
                {
                    // Ondalıklı yazılan tutar iki basamakla görünür; sıra no ve oran tam sayı.
                    var style = cell.Text.Contains(',', StringComparison.Ordinal) || cell.Text.Contains('.', StringComparison.Ordinal) ? 1 : 0;
                    sb.Append("<c r=\"").Append(Ref(c, r)).Append("\" s=\"").Append(style).Append("\"><v>")
                      .Append(n.ToString(CultureInfo.InvariantCulture)).Append("</v></c>");
                }
                else if (cell.Text.Length > 0)
                {
                    Text(sb, Ref(c, r), cell.Text, style: 0);
                }
            }
            sb.Append("</row>");
        }
        sb.Append("</sheetData></worksheet>");
        return sb.ToString();
    }

    private static void Text(StringBuilder sb, string reference, string text, int style) =>
        sb.Append("<c r=\"").Append(reference).Append("\" t=\"inlineStr\" s=\"").Append(style).Append("\"><is><t xml:space=\"preserve\">")
          .Append(SecurityElement.Escape(Clean(text))).Append("</t></is></c>");

    /// <summary>XML 1.0'da yasak karakterler (denetim karakterleri, eşsiz vekil, FFFE/FFFF) atılır; sekme ve satır sonu kalır.</summary>
    internal static string Clean(string text)
    {
        var sb = new StringBuilder(text.Length);
        for (var i = 0; i < text.Length; i++)
        {
            var ch = text[i];
            if (char.IsHighSurrogate(ch) && i + 1 < text.Length && char.IsLowSurrogate(text[i + 1]))
            {
                sb.Append(ch).Append(text[++i]);
            }
            else if (ch is (char)9 or (char)10 or (char)13 or (>= (char)0x20 and <= (char)0xD7FF) or (>= (char)0xE000 and <= (char)0xFFFD))
            {
                sb.Append(ch);
            }
        }
        return sb.ToString();
    }

    /// <summary>0 tabanlı sütun, 1 tabanlı satır → "A1", "AA10".</summary>
    internal static string Ref(int column, int row)
    {
        var name = "";
        for (var n = column + 1; n > 0; n = (n - 1) / 26) name = (char)('A' + (n - 1) % 26) + name;
        return name + row.ToString(CultureInfo.InvariantCulture);
    }

    private static string Workbook(string sheetName) =>
        """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name=""" +
        "\"" + SecurityElement.Escape(sheetName) + "\"" + """ sheetId="1" r:id="rId1"/></sheets></workbook>""";

    private const string ContentTypes =
        """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/></Types>""";

    private const string RootRels =
        """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>""";

    private const string WorkbookRels =
        """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>""";

    /// <summary>Stil 0: genel, 1: #,##0.00 (yerleşik biçim 4), 2: kalın başlık.</summary>
    private const string Styles =
        """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts><fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills><borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="3"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="4" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/><xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>""";
}
