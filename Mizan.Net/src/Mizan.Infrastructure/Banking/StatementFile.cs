using System.Globalization;
using System.IO.Compression;
using System.Text;
using System.Xml;
using Mizan.Domain;
using Mizan.Domain.Banking;

namespace Mizan.Infrastructure.Banking;

/// <summary>
/// Banka ekstresi dosyasını tabloya çevirir: CSV (UTF-8 ya da Windows-1254; ayraç ";", sekme ya da ",") ya da .xlsx
/// (ilk sayfa). Dış kütüphane yok. Excel dosyası sıkıştırılmış XML'dir: açılan boyut sınırlı (sıkıştırma bombası), DTD
/// kapalı. Excel sayıları Türkçe biçime çevrilir ("1234,56") ki ayrıştırıcı tek kuralla okusun.
/// </summary>
public static class StatementFile
{
    public const int MaxBytes = 2 * 1024 * 1024;

    public const string Accept = ".csv,.txt,.xlsx,text/csv,text/plain,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";

    /// <summary>Okunan en çok satır (başlık ve boş satırlar dahil; hareket sınırı ayrıca).</summary>
    public const int MaxSheetRows = 20_000;

    /// <summary>Satır başına okunan en çok sütun.</summary>
    public const int MaxColumns = 60;

    /// <summary>Excel içindeki bir XML parçasının en büyük açılmış boyutu.</summary>
    private const int MaxPartBytes = 32 * 1024 * 1024;

    private const int MaxSharedStrings = 200_000;

    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

    /// <summary>Hücre başına tutulan en çok karakter (fazlası atılır).</summary>
    private const int MaxCell = 4096;

    /// <exception cref="DomainException">Dosya boş, çok büyük, desteklenmeyen biçimde ya da bozuk.</exception>
    /// <exception cref="OperationCanceledException">İstek iptal edildi (Excel okuması parça parça denetler).</exception>
    public static IReadOnlyList<SheetRow> Read(byte[] data, CancellationToken ct = default)
    {
        ArgumentNullException.ThrowIfNull(data);
        if (data.Length == 0) throw new DomainException("Dosya boş.");
        if (data.Length > MaxBytes) throw new DomainException("Ekstre dosyası en çok 2 MB olabilir.");
        if (Starts(data, [0x50, 0x4B, 0x03, 0x04])) return Xlsx(data, ct);
        if (Starts(data, [0xD0, 0xCF, 0x11, 0xE0]))
            throw new DomainException("Eski Excel biçimi (.xls) okunamıyor. Dosyayı Excel'de açıp .xlsx ya da CSV olarak kaydedin.");
        if (Starts(data, "%PDF"u8))
            throw new DomainException("PDF ekstre okunamıyor. Bankanın internet şubesinden Excel ya da CSV çıktısı alın.");
        var text = Decode(data);
        if (text.TrimStart().StartsWith('<'))
            throw new DomainException("Bu dosya Excel değil, web sayfası biçiminde. Excel'de açıp .xlsx ya da CSV olarak kaydedin.");
        return Csv(text);
    }

    private static bool Starts(byte[] data, ReadOnlySpan<byte> magic) => data.AsSpan().StartsWith(magic);

    /// <summary>UTF-8 (BOM'lu ya da geçerli) yoksa Windows-1254 (Türkçe Windows; bankaların çoğu).</summary>
    private static string Decode(byte[] data)
    {
        if (Starts(data, [0xEF, 0xBB, 0xBF])) return Encoding.UTF8.GetString(data, 3, data.Length - 3);
        if (Starts(data, [0xFF, 0xFE])) return Encoding.Unicode.GetString(data, 2, data.Length - 2);
        try
        {
            return new UTF8Encoding(false, throwOnInvalidBytes: true).GetString(data);
        }
        catch (DecoderFallbackException)
        {
            return CodePagesEncodingProvider.Instance.GetEncoding(1254)!.GetString(data);
        }
    }

    // ---- CSV ----

    private static List<SheetRow> Csv(string text)
    {
        var separator = Separator(text);
        var rows = new List<SheetRow>();
        var cells = new List<string>();
        var cell = new StringBuilder();
        var quoted = false;
        var line = 1;
        var rowStart = 1;
        for (var i = 0; i < text.Length; i++)
        {
            var ch = text[i];
            if (quoted)
            {
                if (ch == '"')
                {
                    if (i + 1 < text.Length && text[i + 1] == '"')
                    {
                        cell.Append('"');
                        i++;
                    }
                    else
                    {
                        quoted = false;
                    }
                }
                else
                {
                    if (ch == '\n') line++;
                    if (cell.Length < MaxCell) cell.Append(ch);
                }
                continue;
            }
            if (ch == '"' && cell.Length == 0)
            {
                quoted = true;
            }
            else if (ch == separator)
            {
                AddCell(cells, cell);
            }
            else if (ch is '\n' or '\r')
            {
                if (ch == '\r' && i + 1 < text.Length && text[i + 1] == '\n') i++;
                AddCell(cells, cell);
                AddRow(rows, rowStart, cells);
                cells = [];
                line++;
                rowStart = line;
            }
            else if (cell.Length < MaxCell)
            {
                cell.Append(ch);
            }
        }
        if (cell.Length > 0 || cells.Count > 0)
        {
            AddCell(cells, cell);
            AddRow(rows, rowStart, cells);
        }
        return rows;
    }

    private static void AddCell(List<string> cells, StringBuilder cell)
    {
        if (cells.Count < MaxColumns) cells.Add(cell.ToString());
        cell.Clear();
    }

    private static void AddRow(List<SheetRow> rows, int number, List<string> cells)
    {
        if (cells.All(string.IsNullOrWhiteSpace)) return;
        if (rows.Count >= MaxSheetRows) throw new DomainException($"Dosyada {MaxSheetRows:N0}'den çok satır var; ekstreyi bölün.");
        rows.Add(new(number, cells));
    }

    /// <summary>İlk satırlarda (tırnak dışında) en çok geçen ayraç; eşitlikte ";" (Türkçe Excel'in CSV'si), sekme, ",".</summary>
    private static char Separator(string text)
    {
        int semi = 0, tab = 0, comma = 0, lines = 0;
        var quoted = false;
        foreach (var ch in text)
        {
            if (ch == '"') quoted = !quoted;
            else if (quoted) continue;
            else if (ch == ';') semi++;
            else if (ch == '\t') tab++;
            else if (ch == ',') comma++;
            else if (ch == '\n' && ++lines >= 30) break;
        }
        if (semi >= tab && semi >= comma && semi > 0) return ';';
        if (tab >= comma && tab > 0) return '\t';
        return ',';
    }

    // ---- XLSX ----

    private static readonly XmlReaderSettings XmlSettings = new()
    {
        DtdProcessing = DtdProcessing.Prohibit,
        XmlResolver = null,
        IgnoreComments = true,
        IgnoreProcessingInstructions = true,
        MaxCharactersFromEntities = 0,
        CloseInput = true,
    };

    private const string RelNs = "http://schemas.openxmlformats.org/officeDocument/2006/relationships";

    private static List<SheetRow> Xlsx(byte[] data, CancellationToken ct)
    {
        try
        {
            using var zip = new ZipArchive(new MemoryStream(data, writable: false), ZipArchiveMode.Read);
            var sheetPath = FirstSheet(zip, ct);
            var strings = zip.GetEntry("xl/sharedStrings.xml") is { } ss ? SharedStrings(Part(ss, ct)) : [];
            var sheet = zip.GetEntry(sheetPath) ?? throw new DomainException("Excel dosyasında sayfa bulunamadı.");
            return Sheet(Part(sheet, ct), strings);
        }
        catch (InvalidDataException)
        {
            throw new DomainException("Excel dosyası bozuk ya da okunamıyor.");
        }
        catch (XmlException)
        {
            throw new DomainException("Excel dosyası bozuk ya da okunamıyor.");
        }
    }

    /// <summary>
    /// Parçayı belleğe almadan, açılmış boyut sınırıyla akış olarak verir (bildirilen boyuta güvenilmez). Her okumada
    /// iptal denetlenir: uzun süren ayrıştırma istek kapanınca durur.
    /// </summary>
    private static PartStream Part(ZipArchiveEntry entry, CancellationToken ct)
    {
        if (entry.Length > MaxPartBytes) throw new DomainException("Excel dosyası açıldığında çok büyük.");
        return new PartStream(entry.Open(), ct);
    }

    private sealed class PartStream(Stream inner, CancellationToken ct) : Stream
    {
        private long total;

        public override bool CanRead => true;
        public override bool CanSeek => false;
        public override bool CanWrite => false;
        public override long Length => throw new NotSupportedException();
        public override long Position { get => total; set => throw new NotSupportedException(); }

        public override int Read(byte[] buffer, int offset, int count) => Read(buffer.AsSpan(offset, count));

        public override int Read(Span<byte> buffer)
        {
            ct.ThrowIfCancellationRequested();
            var read = inner.Read(buffer);
            total += read;
            if (total > MaxPartBytes) throw new DomainException("Excel dosyası açıldığında çok büyük.");
            return read;
        }

        public override void Flush() { }
        public override long Seek(long offset, SeekOrigin origin) => throw new NotSupportedException();
        public override void SetLength(long value) => throw new NotSupportedException();
        public override void Write(byte[] buffer, int offset, int count) => throw new NotSupportedException();

        protected override void Dispose(bool disposing)
        {
            if (disposing) inner.Dispose();
            base.Dispose(disposing);
        }
    }

    /// <summary>Çalışma kitabındaki ilk sayfanın zip içindeki yolu.</summary>
    private static string FirstSheet(ZipArchive zip, CancellationToken ct)
    {
        string? relId = null;
        if (zip.GetEntry("xl/workbook.xml") is { } wb)
        {
            using var r = XmlReader.Create(Part(wb, ct), XmlSettings);
            while (r.Read())
                if (r.NodeType == XmlNodeType.Element && r.LocalName == "sheet")
                {
                    relId = r.GetAttribute("id", RelNs);
                    break;
                }
        }
        if (relId is not null && zip.GetEntry("xl/_rels/workbook.xml.rels") is { } rels)
        {
            using var r = XmlReader.Create(Part(rels, ct), XmlSettings);
            while (r.Read())
                if (r.NodeType == XmlNodeType.Element && r.LocalName == "Relationship" && r.GetAttribute("Id") == relId
                    && r.GetAttribute("Target") is { Length: > 0 } target)
                {
                    target = target.Replace('\\', '/');
                    var path = target.StartsWith('/') ? target[1..] : "xl/" + target;
                    if (path.Contains("..", StringComparison.Ordinal)) break;
                    return path;
                }
        }
        return "xl/worksheets/sheet1.xml";
    }

    private static List<string> SharedStrings(Stream xml)
    {
        var output = new List<string>();
        using var r = XmlReader.Create(xml, XmlSettings);
        var sb = new StringBuilder();
        var inSi = false;
        var phonetic = 0;
        // ReadElementContentAsString okuyucuyu sonraki düğüme taşır: o düğüm Read() çağrılmadan işlenmeli.
        var current = false;
        while (current || r.Read())
        {
            current = false;
            if (r.NodeType == XmlNodeType.Element)
            {
                if (r.LocalName == "si")
                {
                    sb.Clear();
                    if (r.IsEmptyElement) Add(output, "");
                    else inSi = true;
                }
                else if (r.LocalName == "rPh" && !r.IsEmptyElement)
                {
                    phonetic++;
                }
                else if (r.LocalName == "t" && inSi && phonetic == 0 && !r.IsEmptyElement)
                {
                    Append(sb, r.ReadElementContentAsString());
                    current = true;
                }
            }
            else if (r.NodeType == XmlNodeType.EndElement)
            {
                if (r.LocalName == "rPh") phonetic--;
                else if (r.LocalName == "si" && inSi)
                {
                    inSi = false;
                    Add(output, sb.ToString());
                }
            }
        }
        return output;
    }

    private static void Add(List<string> strings, string value)
    {
        if (strings.Count >= MaxSharedStrings) throw new DomainException("Excel dosyasında çok fazla metin var.");
        strings.Add(value);
    }

    private static List<SheetRow> Sheet(Stream xml, List<string> strings)
    {
        var rows = new List<SheetRow>();
        using var r = XmlReader.Create(xml, XmlSettings);
        var cells = new List<string>();
        // Satır içi metin (inlineStr) birden çok <t> parçasıdır: hücre başına tek tampon, dolunca eklenmez, hücre
        // </c>'de bir kez yazılır (her parçada dizeyi yeniden kurmak parça sayısı × 4096 karakter ayırır).
        var inline = new StringBuilder();
        var rowNumber = 0;
        string? type = null;
        var column = -1;
        var current = false;   // bkz. SharedStrings
        while (current || r.Read())
        {
            current = false;
            if (r.NodeType == XmlNodeType.Element)
            {
                switch (r.LocalName)
                {
                    case "row":
                        cells = [];
                        rowNumber = int.TryParse(r.GetAttribute("r"), NumberStyles.None, CultureInfo.InvariantCulture, out var n) ? n : rowNumber + 1;
                        if (r.IsEmptyElement) cells = [];
                        break;
                    case "c":
                        type = r.GetAttribute("t");
                        column = r.IsEmptyElement ? -1 : ColumnOf(r.GetAttribute("r")) ?? cells.Count;
                        inline.Clear();
                        break;
                    case "v" when column >= 0 && !r.IsEmptyElement:
                        Put(cells, column, Value(r.ReadElementContentAsString(), type, strings));
                        current = true;
                        break;
                    case "t" when column >= 0 && type == "inlineStr" && !r.IsEmptyElement:
                        Append(inline, r.ReadElementContentAsString());
                        current = true;
                        break;
                }
            }
            else if (r.NodeType == XmlNodeType.EndElement)
            {
                if (r.LocalName == "c")
                {
                    if (column >= 0 && type == "inlineStr" && inline.Length > 0) Put(cells, column, inline.ToString());
                    column = -1;
                }
                else if (r.LocalName == "row")
                {
                    AddRow(rows, rowNumber, cells);
                    cells = [];
                    column = -1;
                }
            }
        }
        return rows;
    }

    private static void Put(List<string> cells, int column, string value)
    {
        if (column >= MaxColumns) return;
        while (cells.Count <= column) cells.Add("");
        cells[column] = value.Length <= MaxCell ? value : value[..MaxCell];
    }

    private static void Append(StringBuilder sb, string text)
    {
        var room = MaxCell - sb.Length;
        if (room > 0) sb.Append(text, 0, Math.Min(room, text.Length));
    }

    private static string Value(string raw, string? type, List<string> strings)
    {
        switch (type)
        {
            case "s":
                return int.TryParse(raw, NumberStyles.None, CultureInfo.InvariantCulture, out var i) && i < strings.Count ? strings[i] : "";
            case "str" or "inlineStr" or "e" or "b":
                return raw;
            case "d":
                return raw.Length >= 10 ? raw[..10] : raw;
            default:
                // Sayı: Türkçe biçime (binlik ayraçsız) — tarih seri numarası da sayı olarak gelir.
                return decimal.TryParse(raw, NumberStyles.Float, CultureInfo.InvariantCulture, out var d)
                    ? Math.Round(d, 6).ToString("0.######", Tr)
                    : raw;
        }
    }

    /// <summary>"B12" → 1 (sıfırdan sütun numarası).</summary>
    private static int? ColumnOf(string? reference)
    {
        if (string.IsNullOrEmpty(reference)) return null;
        var col = 0;
        var letters = 0;
        foreach (var ch in reference)
        {
            if (ch is >= 'A' and <= 'Z')
            {
                col = (col * 26) + (ch - 'A' + 1);
                if (++letters > 3) return null;
            }
            else
            {
                break;
            }
        }
        return letters == 0 ? null : col - 1;
    }
}
