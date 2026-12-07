using System.Text.Json;
using System.Text.Json.Nodes;
using Mizan.Domain.Documents;

namespace Mizan.Domain.Exports;

/// <summary>Yevmiye aktarım dosyasındaki bir alan (Flutter ExportField).</summary>
public enum JournalField
{
    FisNo,
    FisDate,
    Account,
    AccountName,
    DocNo,
    DocDate,
    Note,
    Debit,
    Credit,
    Quantity,
    DocType,
    PartyTaxId,
}

/// <summary>Fişe bölme: her belge ayrı fiş ya da her gün tek fiş.</summary>
public enum FisGroup
{
    Document,
    Day,
}

public sealed record Column<TField>(TField Field, string Header) where TField : struct, Enum;

/// <summary>
/// Muhasebe programının yevmiye içe aktarma biçimi (Flutter ExportLayout). Müşavir hazır biçimi seçip sütunları,
/// sırayı, başlıkları, ayracı, sayı ve tarih biçimini, belge türü kodlarını ve hesap kodu eşlemesini değiştirebilir.
/// JSON biçimi Flutter'la aynı (ayar iki tarafta da okunur).
/// </summary>
public sealed record JournalLayout
{
    public const int HeaderMax = 100;
    public const int CodeMax = 30;
    public const int AccountMapMax = 200;
    public const int MaxFisLimit = 10_000;

    public static readonly IReadOnlyList<string> Separators = [";", ",", "\t"];
    public static readonly IReadOnlyList<string> DateSeparators = [".", "/", "-"];

    public required IReadOnlyList<Column<JournalField>> Columns { get; init; }
    public string Separator { get; init; } = ";";
    public bool DecimalComma { get; init; } = true;
    public bool Header { get; init; } = true;

    /// <summary>Sıfır tutar boş hücre mi, "0,00" mı.</summary>
    public bool ZeroBlank { get; init; }
    public string DateSeparator { get; init; } = ".";
    public FisGroup Group { get; init; } = FisGroup.Document;

    /// <summary>Dosya başına en çok fiş (0: sınırsız). Fazlası yeni dosyaya geçer.</summary>
    public int MaxFis { get; init; }

    /// <summary>Fiş başına en çok satır; günlük fişte aşılırsa yeni fiş açılır.</summary>
    public int MaxRows { get; init; } = 400;

    /// <summary>Windows-1254 (Türkçe) kodlama; değilse UTF-8 (BOM'lu). Yalnız metin (CSV) dosyasında.</summary>
    public bool Cp1254 { get; init; }

    /// <summary>Belge türü sütununa yazılacak kod; tanımsız türde boş.</summary>
    public IReadOnlyDictionary<DocType, string> DocTypeCodes { get; init; } = new Dictionary<DocType, string>();

    /// <summary>Ana hesap → programdaki ayrıntı hesap (ör. 191 → 191.08).</summary>
    public IReadOnlyDictionary<string, string> AccountMap { get; init; } = new Dictionary<string, string>();

    /// <summary>
    /// Yaygın bir programın Excel Veri Aktarımı ekranındaki alanlardan tahmin edilen biçim: ; ayraç, Fiş No + Fiş Tarihi
    /// ile gruplama, dosya başına 50 fiş, fiş başına 400 satır. Kesin şablon gelince güncellenir.
    /// </summary>
    public static readonly JournalLayout FisAktarim = new()
    {
        Columns =
        [
            new(JournalField.FisNo, "Fiş No"), new(JournalField.FisDate, "Fiş Tarihi"), new(JournalField.Account, "Hesap Kodu"),
            new(JournalField.DocNo, "Evrak No"), new(JournalField.DocDate, "Evrak Tarihi"), new(JournalField.Note, "Açıklama"),
            new(JournalField.Debit, "Borç"), new(JournalField.Credit, "Alacak"), new(JournalField.Quantity, "Miktar"),
            new(JournalField.DocType, "Belge Türü"),
        ],
        MaxFis = 50,
        Cp1254 = true,
        DocTypeCodes = new Dictionary<DocType, string> { [DocType.EInvoice] = "EF" },
    };

    /// <summary>Önceki sürümün genel yevmiye dosyası.</summary>
    public static readonly JournalLayout General = new()
    {
        Columns =
        [
            new(JournalField.FisNo, "Fiş Sıra"), new(JournalField.FisDate, "Tarih"), new(JournalField.Account, "Hesap Kodu"),
            new(JournalField.AccountName, "Hesap Adı"), new(JournalField.Note, "Açıklama"), new(JournalField.Debit, "Borç"),
            new(JournalField.Credit, "Alacak"), new(JournalField.DocType, "Belge Türü"), new(JournalField.DocNo, "Belge No"),
            new(JournalField.PartyTaxId, "Karşı taraf VKN/TCKN"),
        ],
        ZeroBlank = true,
        DocTypeCodes = Enum.GetValues<DocType>().ToDictionary(t => t, t => t.Label()),
    };

    /// <summary>Alanın varsayılan sütun başlığı.</summary>
    public static string DefaultHeader(JournalField field) => field switch
    {
        JournalField.FisNo => "Fiş No",
        JournalField.FisDate => "Fiş Tarihi",
        JournalField.Account => "Hesap Kodu",
        JournalField.AccountName => "Hesap Adı",
        JournalField.DocNo => "Evrak No",
        JournalField.DocDate => "Evrak Tarihi",
        JournalField.Note => "Açıklama",
        JournalField.Debit => "Borç",
        JournalField.Credit => "Alacak",
        JournalField.Quantity => "Miktar",
        JournalField.DocType => "Belge Türü",
        _ => "Karşı taraf VKN/TCKN",
    };

    public JsonObject ToJson()
    {
        var columns = new JsonArray();
        foreach (var c in Columns) columns.Add(new JsonArray(ExportJson.Name(c.Field), c.Header));
        var codes = new JsonObject();
        foreach (var (type, code) in DocTypeCodes.OrderBy(e => e.Key)) codes[ExportJson.Name(type)] = code;
        var map = new JsonObject();
        foreach (var (from, to) in AccountMap.OrderBy(e => e.Key, StringComparer.Ordinal)) map[from] = to;
        return new JsonObject
        {
            ["columns"] = columns,
            ["separator"] = Separator,
            ["decimalComma"] = DecimalComma,
            ["header"] = Header,
            ["zeroBlank"] = ZeroBlank,
            ["dateSep"] = DateSeparator,
            ["group"] = ExportJson.Name(Group),
            ["maxFis"] = MaxFis,
            ["cp1254"] = Cp1254,
            ["docTypeCodes"] = codes,
            ["accountMap"] = map,
        };
    }

    /// <summary>Saklanan ayar; tanınmayan ya da sınır dışı değerler varsayılandan (fiş aktarımı) alınır.</summary>
    public static JournalLayout FromJson(JsonObject? m)
    {
        var d = FisAktarim;
        if (m is null) return d;
        var columns = ExportJson.Columns<JournalField>(m["columns"], HeaderMax);
        var codes = new Dictionary<DocType, string>();
        if (m["docTypeCodes"] is JsonObject codeNode)
        {
            foreach (var (key, value) in codeNode)
            {
                if (ExportJson.Parse<DocType>(key) is { } type && ExportJson.String(value) is { Length: <= CodeMax } code)
                    codes[type] = code;
            }
        }
        var accounts = new Dictionary<string, string>(StringComparer.Ordinal);
        if (m["accountMap"] is JsonObject mapNode)
        {
            foreach (var (key, value) in mapNode.Take(AccountMapMax))
            {
                var from = key.Trim();
                if (ExportJson.String(value)?.Trim() is { Length: > 0 and <= CodeMax } to && from.Length is > 0 and <= CodeMax)
                    accounts[from] = to;
            }
        }
        return new JournalLayout
        {
            Columns = columns.Count == 0 ? d.Columns : columns,
            Separator = ExportJson.String(m["separator"]) is { } sep && Separators.Contains(sep) ? sep : d.Separator,
            DecimalComma = ExportJson.Bool(m["decimalComma"]) ?? d.DecimalComma,
            Header = ExportJson.Bool(m["header"]) ?? d.Header,
            ZeroBlank = ExportJson.Bool(m["zeroBlank"]) ?? d.ZeroBlank,
            DateSeparator = ExportJson.String(m["dateSep"]) is { } ds && DateSeparators.Contains(ds) ? ds : d.DateSeparator,
            Group = ExportJson.Parse<FisGroup>(ExportJson.String(m["group"])) ?? d.Group,
            MaxFis = ExportJson.Int(m["maxFis"]) is { } n and >= 0 and <= MaxFisLimit ? n : d.MaxFis,
            Cp1254 = ExportJson.Bool(m["cp1254"]) ?? d.Cp1254,
            DocTypeCodes = codes,
            AccountMap = accounts,
        };
    }

    /// <summary>Bozuk ya da boş ayar varsayılana döner.</summary>
    public static JournalLayout Decode(string? json) => FromJson(ExportJson.Object(json));

    public string Encode() => ToJson().ToJsonString(ExportJson.Options);
}

/// <summary>Aktarım ayarlarının JSON yardımcıları: adlar Flutter'daki gibi camelCase, her değer hoşgörüyle okunur.</summary>
internal static class ExportJson
{
    /// <summary>Türkçe harf kaçışsız yazılır (kaçış dizisi 6 karakter tutar, ayar boyut sınırını erken doldurur). JSON yalnız
    /// veritabanında durur, HTML'e gömülmez.</summary>
    public static readonly JsonSerializerOptions Options = new() { Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

    public static string Name<T>(T value) where T : struct, Enum => JsonNamingPolicy.CamelCase.ConvertName(value.ToString());

    public static T? Parse<T>(string? name) where T : struct, Enum =>
        name is null ? null : Enum.GetValues<T>().Cast<T?>().FirstOrDefault(v => Name(v!.Value) == name);

    public static string? String(JsonNode? node) =>
        node is JsonValue v && v.GetValueKind() == JsonValueKind.String ? v.GetValue<string>() : null;

    public static bool? Bool(JsonNode? node) =>
        node is JsonValue v && v.GetValueKind() is JsonValueKind.True or JsonValueKind.False ? v.GetValue<bool>() : null;

    public static int? Int(JsonNode? node) =>
        node is JsonValue v && v.GetValueKind() == JsonValueKind.Number && v.TryGetValue<int>(out var n) ? n : null;

    public static JsonObject? Object(string? json)
    {
        if (string.IsNullOrWhiteSpace(json)) return null;
        try
        {
            return JsonNode.Parse(json) as JsonObject;
        }
        catch (JsonException)
        {
            return null;
        }
    }

    /// <summary>[[alan, başlık], ...]; tanınmayan alan, boş ya da uzun başlık atlanır, aynı alan bir kez.</summary>
    public static List<Column<T>> Columns<T>(JsonNode? node, int headerMax) where T : struct, Enum
    {
        var columns = new List<Column<T>>();
        if (node is not JsonArray array) return columns;
        foreach (var item in array)
        {
            if (item is not JsonArray { Count: 2 } pair) continue;
            if (Parse<T>(String(pair[0])) is not { } field || String(pair[1]) is not { } header) continue;
            header = header.Trim();
            if (header.Length is 0 || header.Length > headerMax || header.Any(char.IsControl)) continue;
            if (columns.Any(c => EqualityComparer<T>.Default.Equals(c.Field, field))) continue;
            columns.Add(new Column<T>(field, header));
        }
        return columns;
    }
}
