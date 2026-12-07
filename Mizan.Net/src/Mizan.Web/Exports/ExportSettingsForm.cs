using System.Text.RegularExpressions;
using Mizan.Domain.Documents;
using Mizan.Domain.Exports;

namespace Mizan.Web.Exports;

/// <summary>
/// Büronun aktarım ayarı formu. Her biçimde bütün alanlar listelenir: müşavir dahil edeceklerini işaretler,
/// sırasını (1, 2, 3...) ve sütun başlığını yazar. Boş başlık varsayılan başlıktır.
/// </summary>
public sealed partial class ExportSettingsForm
{
    public const int AccountMapTextMax = 8_000;

    public Guid OfficeId { get; set; }
    public List<ColumnInput> Journal { get; set; } = [];
    public List<ColumnInput> Invoices { get; set; } = [];
    public List<ColumnInput> VatList { get; set; } = [];

    /// <summary>"noktalivirgul", "virgul" ya da "sekme".</summary>
    public string? Separator { get; set; } = "noktalivirgul";
    public bool DecimalComma { get; set; }
    public bool Header { get; set; }
    public bool ZeroBlank { get; set; }
    public string? DateSeparator { get; set; } = ".";
    public FisGroup Group { get; set; }
    public int MaxFis { get; set; }
    public bool Cp1254 { get; set; }
    public List<CodeInput> DocTypeCodes { get; set; } = [];

    /// <summary>Her satırda bir eşleme: "191 = 191.08".</summary>
    public string? AccountMap { get; set; }

    public bool InvoicesDecimalComma { get; set; }
    public string? InvoicesDateSeparator { get; set; } = ".";
    public bool VatListDecimalComma { get; set; }
    public string? VatListDateSeparator { get; set; } = "/";

    /// <summary>"kaydet" ya da "sifirla".</summary>
    public string? Action { get; set; }

    public sealed class ColumnInput
    {
        /// <summary>Alanın adı (enum adı).</summary>
        public string Field { get; set; } = "";
        public bool Include { get; set; }
        public int? Order { get; set; }
        public string? Header { get; set; }
    }

    public sealed class CodeInput
    {
        public DocType Type { get; set; }
        public string? Code { get; set; }
    }

    public static readonly IReadOnlyList<(string Value, string Text, string Char)> Separators =
        [("noktalivirgul", "Noktalı virgül (;)", ";"), ("virgul", "Virgül (,)", ","), ("sekme", "Sekme", "\t")];

    public static ExportSettingsForm From(Guid officeId, ExportSettings s)
    {
        ArgumentNullException.ThrowIfNull(s);
        var j = s.Journal;
        return new()
        {
            OfficeId = officeId,
            Journal = Rows(j.Columns, JournalLayout.DefaultHeader),
            Invoices = Rows(s.Invoices.Columns, ListExports.DefaultHeader),
            VatList = Rows(s.VatList.Columns, ListExports.DefaultHeader),
            Separator = Separators.First(x => x.Char == j.Separator).Value,
            DecimalComma = j.DecimalComma,
            Header = j.Header,
            ZeroBlank = j.ZeroBlank,
            DateSeparator = j.DateSeparator,
            Group = j.Group,
            MaxFis = j.MaxFis,
            Cp1254 = j.Cp1254,
            DocTypeCodes = [.. Enum.GetValues<DocType>().Select(t => new CodeInput { Type = t, Code = j.DocTypeCodes.GetValueOrDefault(t) })],
            AccountMap = string.Join("\n", j.AccountMap.OrderBy(e => e.Key, StringComparer.Ordinal).Select(e => $"{e.Key} = {e.Value}")),
            InvoicesDecimalComma = s.Invoices.DecimalComma,
            InvoicesDateSeparator = s.Invoices.DateSeparator,
            VatListDecimalComma = s.VatList.DecimalComma,
            VatListDateSeparator = s.VatList.DateSeparator,
        };
    }

    /// <summary>Seçili alanlar önce (ayardaki sırayla), sonra seçilmeyenler (alan sırasıyla).</summary>
    private static List<ColumnInput> Rows<T>(IReadOnlyList<Column<T>> columns, Func<T, string> defaultHeader) where T : struct, Enum
    {
        var rows = columns.Select((c, i) => new ColumnInput { Field = c.Field.ToString(), Include = true, Order = i + 1, Header = c.Header }).ToList();
        rows.AddRange(Enum.GetValues<T>().Where(f => !columns.Any(c => EqualityComparer<T>.Default.Equals(c.Field, f)))
            .Select(f => new ColumnInput { Field = f.ToString(), Header = defaultHeader(f) }));
        return rows;
    }

    /// <summary>Ayara çevirir; hatalar <paramref name="errors"/>'a yazılır, varsa null döner.</summary>
    public ExportSettings? ToSettings(List<string> errors)
    {
        ArgumentNullException.ThrowIfNull(errors);
        var journalColumns = Columns<JournalField>(Journal, JournalLayout.DefaultHeader, "Yevmiye", errors);
        var invoiceColumns = Columns<InvoiceField>(Invoices, ListExports.DefaultHeader, "Fatura listesi", errors);
        var vatColumns = Columns<VatListField>(VatList, ListExports.DefaultHeader, "İndirilecek KDV listesi", errors);

        // Gönderilmeyen seçim (boş) varsayılandır.
        var separator = Separators.FirstOrDefault(x => x.Value == (Separator ?? "noktalivirgul")).Char;
        if (separator is null) errors.Add("Ayraç seçin.");
        var journalDate = DateSeparatorOf(DateSeparator, JournalLayout.FisAktarim.DateSeparator, "Yevmiye", errors);
        var invoiceDate = DateSeparatorOf(InvoicesDateSeparator, ListExports.InvoiceDefault.DateSeparator, "Fatura listesi", errors);
        var vatDate = DateSeparatorOf(VatListDateSeparator, ListExports.VatListDefault.DateSeparator, "İndirilecek KDV listesi", errors);
        if (!Enum.IsDefined(Group)) errors.Add("Fiş bölmesini seçin.");
        if (MaxFis is < 0 or > JournalLayout.MaxFisLimit) errors.Add($"Dosya başına fiş 0 ile {JournalLayout.MaxFisLimit:N0} arasında olmalı (0: sınırsız).");

        var codes = new Dictionary<DocType, string>();
        foreach (var c in DocTypeCodes)
        {
            var code = c.Code?.Trim();
            if (string.IsNullOrEmpty(code)) continue;
            if (!Enum.IsDefined(c.Type)) continue;
            if (code.Length > JournalLayout.CodeMax || code.Any(char.IsControl)) errors.Add($"{c.Type.Label()} kodu en çok {JournalLayout.CodeMax} karakter olmalı.");
            else codes[c.Type] = code;
        }

        var accounts = ParseAccountMap(AccountMap, errors);
        if (errors.Count > 0) return null;

        return new ExportSettings(
            JournalLayout.FisAktarim with
            {
                Columns = journalColumns,
                Separator = separator!,
                DecimalComma = DecimalComma,
                Header = Header,
                ZeroBlank = ZeroBlank,
                DateSeparator = journalDate,
                Group = Group,
                MaxFis = MaxFis,
                Cp1254 = Cp1254,
                DocTypeCodes = codes,
                AccountMap = accounts,
            },
            new ListLayout<InvoiceField> { Columns = invoiceColumns, DecimalComma = InvoicesDecimalComma, DateSeparator = invoiceDate },
            new ListLayout<VatListField> { Columns = vatColumns, DecimalComma = VatListDecimalComma, DateSeparator = vatDate });
    }

    private static List<Column<T>> Columns<T>(List<ColumnInput> rows, Func<T, string> defaultHeader, string section, List<string> errors)
        where T : struct, Enum
    {
        var picked = new List<(int Order, int Index, Column<T> Column)>();
        for (var i = 0; i < rows.Count; i++)
        {
            var row = rows[i];
            if (!row.Include) continue;
            if (!Enum.TryParse<T>(row.Field, out var field) || !Enum.IsDefined(field) || int.TryParse(row.Field, out _)) continue;
            if (picked.Any(p => EqualityComparer<T>.Default.Equals(p.Column.Field, field))) continue;
            var header = string.IsNullOrWhiteSpace(row.Header) ? defaultHeader(field) : row.Header.Trim();
            if (header.Length > JournalLayout.HeaderMax || header.Any(char.IsControl))
            {
                errors.Add($"{section}: \"{Short(header)}\" başlığı en çok {JournalLayout.HeaderMax} karakter olmalı.");
                continue;
            }
            picked.Add((row.Order ?? int.MaxValue, i, new Column<T>(field, header)));
        }
        if (picked.Count == 0) errors.Add($"{section}: en az bir sütun seçin.");
        return [.. picked.OrderBy(p => p.Order).ThenBy(p => p.Index).Select(p => p.Column)];
    }

    /// <summary>"191 = 191.08" satırları; boş satır ve # ile başlayan not atlanır.</summary>
    public static Dictionary<string, string> ParseAccountMap(string? text, List<string> errors)
    {
        ArgumentNullException.ThrowIfNull(errors);
        var map = new Dictionary<string, string>(StringComparer.Ordinal);
        if (string.IsNullOrWhiteSpace(text)) return map;
        if (text.Length > AccountMapTextMax)
        {
            errors.Add("Hesap eşlemesi çok uzun.");
            return map;
        }
        var lines = text.Split('\n');
        for (var i = 0; i < lines.Length; i++)
        {
            var line = lines[i].Trim();
            if (line.Length == 0 || line.StartsWith('#')) continue;
            var m = MapLine().Match(line);
            if (!m.Success)
            {
                errors.Add($"Hesap eşlemesi {i + 1}. satır \"ana hesap = ayrıntı hesap\" biçiminde olmalı (ör. 191 = 191.08).");
                continue;
            }
            if (map.Count >= JournalLayout.AccountMapMax)
            {
                errors.Add($"En çok {JournalLayout.AccountMapMax} hesap eşlemesi girilebilir.");
                break;
            }
            map[m.Groups[1].Value] = m.Groups[2].Value;
        }
        return map;
    }

    private static string DateSeparatorOf(string? value, string fallback, string section, List<string> errors)
    {
        if (string.IsNullOrEmpty(value)) return fallback;
        if (JournalLayout.DateSeparators.Contains(value)) return value;
        errors.Add($"{section}: tarih ayracı nokta, eğik çizgi ya da tire olmalı.");
        return fallback;
    }

    private static string Short(string s) => s.Length <= 30 ? s : string.Concat(s.AsSpan(0, 30), "…");

    [GeneratedRegex(@"^([0-9A-Za-z][0-9A-Za-z._\-]{0,29})\s*=\s*([0-9A-Za-z][0-9A-Za-z._\-]{0,29})$")]
    private static partial Regex MapLine();
}
