using System.Text;

namespace Mizan.Domain.Exports;

/// <summary>
/// Aktarım hücresi. <see cref="Text"/> dosyadaki yazımı (biçim ayarına göre); <see cref="Number"/> varsa Excel'e
/// sayı olarak yazılır. Metin hiçbir zaman formül olarak yazılmaz.
/// </summary>
public sealed record ExportCell(string Text, decimal? Number = null)
{
    public static implicit operator ExportCell(string text) => new(text);
}

/// <summary>Bir aktarım dosyasının içeriği: başlık (yoksa null) ve satırlar.</summary>
public sealed record ExportTable(IReadOnlyList<string>? Header, IReadOnlyList<IReadOnlyList<ExportCell>> Rows)
{
    /// <summary>Ayraçlı metin. Başlıkla satırlar aynı hücre kuralından geçer (Flutter export.dart).</summary>
    public string ToCsv(string separator)
    {
        var sb = new StringBuilder();
        if (Header is not null) sb.Append(string.Join(separator, Header.Select(h => Csv.Cell(h, separator)))).Append('\n');
        foreach (var row in Rows) sb.Append(string.Join(separator, row.Select(c => Csv.Cell(c.Text, separator)))).Append('\n');
        return sb.ToString();
    }
}

public static class Csv
{
    private static readonly char[] FormulaStart = ['=', '+', '-', '@', '\t', '\r'];

    /// <summary>
    /// Formül gibi başlayan metin (= + - @ sekme) Excel'de çalışmasın diye başına ' konur; ayraç, tırnak ya da satır
    /// sonu içeren hücre tırnak içine alınır.
    /// </summary>
    public static string Cell(string value, string separator)
    {
        ArgumentNullException.ThrowIfNull(value);
        var s = value.Length > 0 && FormulaStart.Contains(value[0]) ? "'" + value : value;
        var quote = s.Contains(separator, StringComparison.Ordinal) || s.Contains('"', StringComparison.Ordinal)
            || s.Contains('\n', StringComparison.Ordinal) || s.Contains('\r', StringComparison.Ordinal);
        return quote ? "\"" + s.Replace("\"", "\"\"", StringComparison.Ordinal) + "\"" : s;
    }

    /// <summary>Dosyaya yazılacak baytlar: Windows-1254 (Türkçe) ya da BOM'lu UTF-8. 1254'te olmayan karakter "?".</summary>
    public static byte[] Bytes(string text, bool cp1254)
    {
        ArgumentNullException.ThrowIfNull(text);
        if (!cp1254) return [0xEF, 0xBB, 0xBF, .. Encoding.UTF8.GetBytes(text)];
        var bytes = new List<byte>(text.Length);
        foreach (var rune in text.EnumerateRunes())
        {
            var r = rune.Value;
            if (r < 0x80) bytes.Add((byte)r);
            else if (Cp1254.TryGetValue(r, out var b)) bytes.Add(b);
            else if (r is >= 0xA0 and <= 0xFF && !Cp1254Taken.Contains(r)) bytes.Add((byte)r);
            else bytes.Add(0x3F);
        }
        return [.. bytes];
    }

    /// <summary>Windows-1254'te Latin-1'den farklı olan karakterler.</summary>
    private static readonly Dictionary<int, byte> Cp1254 = new()
    {
        [0x20AC] = 0x80, [0x201A] = 0x82, [0x0192] = 0x83, [0x201E] = 0x84, [0x2026] = 0x85, [0x2020] = 0x86, [0x2021] = 0x87,
        [0x02C6] = 0x88, [0x2030] = 0x89, [0x0160] = 0x8A, [0x2039] = 0x8B, [0x0152] = 0x8C, [0x2018] = 0x91, [0x2019] = 0x92,
        [0x201C] = 0x93, [0x201D] = 0x94, [0x2022] = 0x95, [0x2013] = 0x96, [0x2014] = 0x97, [0x02DC] = 0x98, [0x2122] = 0x99,
        [0x0161] = 0x9A, [0x203A] = 0x9B, [0x0153] = 0x9C, [0x0178] = 0x9F, [0x011E] = 0xD0, [0x0130] = 0xDD, [0x015E] = 0xDE,
        [0x011F] = 0xF0, [0x0131] = 0xFD, [0x015F] = 0xFE,
    };

    /// <summary>Latin-1'de olup Windows-1254'te Türkçe harfe verilmiş konumlar (Ð Ý Þ ð ý þ).</summary>
    private static readonly HashSet<int> Cp1254Taken = [0xD0, 0xDD, 0xDE, 0xF0, 0xFD, 0xFE];
}
