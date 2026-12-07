using System.Globalization;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;

namespace Mizan.Domain.Exports;

/// <summary>Fatura listesi alanı: her KDV oranı bir satır.</summary>
public enum InvoiceField
{
    Date,
    Number,
    Series,
    SequenceNo,
    Ettn,
    DocType,
    Direction,
    PartyName,
    PartyTaxId,
    Rate,
    Base,
    Vat,
    Gross,
    DocTotal,
    Payment,
    Category,
}

/// <summary>GİB İndirilecek KDV Listesi alanı (KDV-1 eki).</summary>
public enum VatListField
{
    RowNo,
    Date,
    Series,
    SequenceNo,
    SellerName,
    SellerTaxId,
    Kind,
    Quantity,
    Base,
    Vat,
    NonWithheldVat,
    Form2PaidVat,
    TotalDeductible,
    Period,
}

/// <summary>Satır listesi biçimi: sütunlar (alan + başlık, sıra), ondalık ayırıcı ve tarih ayırıcısı.</summary>
public sealed record ListLayout<TField> where TField : struct, Enum
{
    public required IReadOnlyList<Column<TField>> Columns { get; init; }
    public bool DecimalComma { get; init; } = true;
    public string DateSeparator { get; init; } = ".";

    public JsonObject ToJson()
    {
        var columns = new JsonArray();
        foreach (var c in Columns) columns.Add(new JsonArray(ExportJson.Name(c.Field), c.Header));
        return new JsonObject { ["columns"] = columns, ["decimalComma"] = DecimalComma, ["dateSep"] = DateSeparator };
    }

    internal static ListLayout<TField> FromJson(JsonObject? m, ListLayout<TField> fallback)
    {
        ArgumentNullException.ThrowIfNull(fallback);
        if (m is null) return fallback;
        var columns = ExportJson.Columns<TField>(m["columns"], JournalLayout.HeaderMax);
        return new ListLayout<TField>
        {
            Columns = columns.Count == 0 ? fallback.Columns : columns,
            DecimalComma = ExportJson.Bool(m["decimalComma"]) ?? fallback.DecimalComma,
            DateSeparator = ExportJson.String(m["dateSep"]) is { } ds && JournalLayout.DateSeparators.Contains(ds) ? ds : fallback.DateSeparator,
        };
    }

    internal ExportCell Amount(decimal? v)
    {
        if (v is not { } value) return "";
        var s = Money.R2(value).ToString("0.00", CultureInfo.InvariantCulture);
        return new ExportCell(DecimalComma ? s.Replace('.', ',') : s, Money.R2(value));
    }

    internal string Day(DateOnly d) => string.Join(DateSeparator,
        d.Day.ToString("00", CultureInfo.InvariantCulture), d.Month.ToString("00", CultureInfo.InvariantCulture),
        d.Year.ToString(CultureInfo.InvariantCulture));
}

public static partial class ListExports
{
    /// <summary>
    /// Muhasebe programının fatura aktarımı için tahmini biçim (gerçek şablon gelince güncellenir): belge başına
    /// her KDV oranı bir satır.
    /// </summary>
    public static readonly ListLayout<InvoiceField> InvoiceDefault = new()
    {
        Columns =
        [
            new(InvoiceField.Date, "Fatura Tarihi"), new(InvoiceField.Number, "Fatura No"), new(InvoiceField.DocType, "Belge Türü"),
            new(InvoiceField.Direction, "Alış/Satış"), new(InvoiceField.PartyName, "Cari Unvan"),
            new(InvoiceField.PartyTaxId, "VKN/TCKN"), new(InvoiceField.Rate, "KDV Oranı"), new(InvoiceField.Base, "Matrah"),
            new(InvoiceField.Vat, "KDV Tutarı"), new(InvoiceField.Gross, "KDV Dahil Tutar"), new(InvoiceField.Ettn, "ETTN"),
            new(InvoiceField.Payment, "Ödeme Şekli"), new(InvoiceField.Category, "Gider Türü"),
        ],
    };

    /// <summary>
    /// GİB İndirilecek KDV Listesi. Son üç tutar sütununun adı ve doldurma kuralı GİB'in 02.07.2024 duyurusundan;
    /// öteki başlıklar ve sıra GİB'in örnek Excel'iyle karşılaştırılmalı (müşavir ayarlardan değiştirebilir).
    /// </summary>
    public static readonly ListLayout<VatListField> VatListDefault = new()
    {
        Columns =
        [
            new(VatListField.RowNo, "Sıra No"), new(VatListField.Date, "Alış Faturasının Tarihi"),
            new(VatListField.Series, "Alış Faturasının Serisi"), new(VatListField.SequenceNo, "Alış Faturasının Sıra No'su"),
            new(VatListField.SellerName, "Satıcının Adı-Soyadı / Unvanı"),
            new(VatListField.SellerTaxId, "Satıcının Vergi Kimlik Numarası / TC Kimlik Numarası"),
            new(VatListField.Kind, "Alınan Mal ve/veya Hizmetin Cinsi"), new(VatListField.Quantity, "Alınan Mal ve/veya Hizmetin Miktarı"),
            new(VatListField.Base, "Alınan Mal ve/veya Hizmetin KDV Hariç Tutarı"), new(VatListField.Vat, "KDV'si"),
            new(VatListField.NonWithheldVat, "Tevkifata Tabi Olmayan ve Bu Dönemde İndirilen KDV Tutarı"),
            new(VatListField.Form2PaidVat, "2 Nolu Beyannamede Ödenen KDV Tutarı"),
            new(VatListField.TotalDeductible, "Toplam İndirilecek KDV Tutarı"),
            new(VatListField.Period, "Belgenin İndirim Hakkının Kullanıldığı KDV Dönemi"),
        ],
        DateSeparator = "/",
    };

    /// <summary>Haziran 2024'ten önceki dönemde yeni üç sütun boş bırakılır (GİB duyurusu).</summary>
    private static readonly DateOnly NewColumnsFrom = new(2024, 6, 1);

    public static string DefaultHeader(InvoiceField field) => InvoiceDefault.Columns.FirstOrDefault(c => c.Field == field)?.Header ?? field switch
    {
        InvoiceField.Series => "Seri",
        InvoiceField.SequenceNo => "Sıra No",
        InvoiceField.DocTotal => "Belge Toplamı",
        _ => field.ToString(),
    };

    public static string DefaultHeader(VatListField field) => VatListDefault.Columns.First(c => c.Field == field).Header;

    /// <summary>Fatura listesi: belge başına her KDV oranı bir satır; KDV ayrımı olmayan belge tek satır.</summary>
    public static ExportTable Invoices(IEnumerable<Document> docs, ListLayout<InvoiceField> l)
    {
        ArgumentNullException.ThrowIfNull(docs);
        ArgumentNullException.ThrowIfNull(l);
        var rows = new List<IReadOnlyList<ExportCell>>();
        foreach (var d in docs.OrderBy(d => d.Day).ThenBy(d => d.CreatedAt))
        {
            var (series, sequence) = Split(d.Number);
            IEnumerable<VatLine?> lines = d.Lines.Count == 0 ? new VatLine?[] { null } : d.Lines.Cast<VatLine?>();
            foreach (var line in lines)
            {
                ExportCell Value(InvoiceField f) => f switch
                {
                    InvoiceField.Date => l.Day(d.Day),
                    InvoiceField.Number => d.Number ?? "",
                    InvoiceField.Series => series,
                    InvoiceField.SequenceNo => sequence,
                    InvoiceField.Ettn => d.Ettn ?? "",
                    InvoiceField.DocType => d.Type.Label(),
                    InvoiceField.Direction => d.IsSale ? "Satış" : "Alış",
                    InvoiceField.PartyName => d.PartyName ?? "",
                    InvoiceField.PartyTaxId => d.PartyTaxId ?? "",
                    InvoiceField.Rate => line is null ? "" : new ExportCell(line.Rate.ToString(CultureInfo.InvariantCulture), line.Rate),
                    InvoiceField.Base => l.Amount(line?.Base),
                    InvoiceField.Vat => l.Amount(line?.Vat),
                    InvoiceField.Gross => l.Amount(line?.Gross),
                    InvoiceField.DocTotal => l.Amount(d.Total),
                    InvoiceField.Payment => PaymentLabel(d.Payment),
                    _ => d.IsSale ? "" : d.Category.Label(),
                };
                rows.Add([.. l.Columns.Select(c => Value(c.Field))]);
            }
        }
        return new ExportTable([.. l.Columns.Select(c => c.Header)], rows);
    }

    /// <summary>
    /// İndirilecek KDV listesi: kayda girmiş alış belgelerinden indirilecek KDV'si (önerilen kayıtta 191) olanlar.
    /// Tevkifat modelde yok: GİB kuralına göre tevkifatsız faturada ilk iki yeni sütun boş, toplam sütununa
    /// indirilen KDV yazılır.
    /// </summary>
    /// <param name="period">Listenin KDV dönemi (ayın herhangi bir günü).</param>
    public static ExportTable VatList(IEnumerable<Document> docs, Company company, PostingConfig config, DateOnly period, ListLayout<VatListField> l)
    {
        ArgumentNullException.ThrowIfNull(docs);
        ArgumentNullException.ThrowIfNull(l);
        var month = new DateOnly(period.Year, period.Month, 1);
        var periodText = month.ToString("yyyy'/'MM", CultureInfo.InvariantCulture);
        var newColumns = month >= NewColumnsFrom;
        var rows = new List<IReadOnlyList<ExportCell>>();
        foreach (var d in docs.Where(d => !d.IsSale).OrderBy(d => d.Day).ThenBy(d => d.CreatedAt))
        {
            var deductible = Money.R2(Posting.Suggest(d, company, config).Where(e => e.Account == "191").Sum(e => e.Debit));
            if (deductible <= 0) continue;
            var (series, sequence) = Split(d.Number);
            var no = rows.Count + 1;
            ExportCell Value(VatListField f) => f switch
            {
                VatListField.RowNo => new ExportCell(no.ToString(CultureInfo.InvariantCulture), no),
                VatListField.Date => l.Day(d.Day),
                VatListField.Series => series,
                VatListField.SequenceNo => sequence,
                VatListField.SellerName => d.PartyName ?? "",
                VatListField.SellerTaxId => d.PartyTaxId ?? "",
                VatListField.Kind => d.Category.Label(),
                VatListField.Quantity => "",
                VatListField.Base => l.Amount(d.BaseTotal),
                VatListField.Vat => l.Amount(d.VatTotal),
                VatListField.NonWithheldVat or VatListField.Form2PaidVat => "",
                VatListField.TotalDeductible => newColumns ? l.Amount(deductible) : "",
                _ => periodText,
            };
            rows.Add([.. l.Columns.Select(c => Value(c.Field))]);
        }
        return new ExportTable([.. l.Columns.Select(c => c.Header)], rows);
    }

    /// <summary>
    /// GİB e-belge numarası (3 karakter seri + yıl + 9 hane sıra, ör. G7K2022000101520) seri ve sıraya ayrılır;
    /// başka numara olduğu gibi sıra no olur.
    /// </summary>
    public static (string Series, string Sequence) Split(string? number)
    {
        var n = number?.Trim() ?? "";
        var m = EDocumentNumber().Match(n);
        return m.Success ? (m.Groups[1].Value, m.Groups[2].Value) : ("", n);
    }

    private static string PaymentLabel(Payment p) => p switch
    {
        Payment.Cash => "Nakit",
        Payment.Card => "Kart",
        Payment.Bank => "Banka",
        _ => "Vadeli",
    };

    [GeneratedRegex(@"^([A-Z0-9]{3})(20\d{2}\d{9})$")]
    private static partial Regex EDocumentNumber();
}

/// <summary>Büronun aktarım ayarları (tek JSON): yevmiye, fatura listesi ve İndirilecek KDV listesi biçimleri.</summary>
public sealed record ExportSettings(JournalLayout Journal, ListLayout<InvoiceField> Invoices, ListLayout<VatListField> VatList)
{
    public const int JsonMax = 32 * 1024;

    public static readonly ExportSettings Default = new(JournalLayout.FisAktarim, ListExports.InvoiceDefault, ListExports.VatListDefault);

    public string Encode() => new JsonObject
    {
        ["journal"] = Journal.ToJson(),
        ["invoices"] = Invoices.ToJson(),
        ["vatList"] = VatList.ToJson(),
    }.ToJsonString(ExportJson.Options);

    /// <summary>Bozuk, boş ya da çok büyük ayar varsayılana döner; bölümler ayrı ayrı okunur.</summary>
    public static ExportSettings Decode(string? json)
    {
        if (json is null || json.Length > JsonMax) return Default;
        var m = ExportJson.Object(json);
        if (m is null) return Default;
        return new(
            JournalLayout.FromJson(m["journal"] as JsonObject),
            ListLayoutJson.Read(m["invoices"] as JsonObject, ListExports.InvoiceDefault),
            ListLayoutJson.Read(m["vatList"] as JsonObject, ListExports.VatListDefault));
    }
}

internal static class ListLayoutJson
{
    public static ListLayout<T> Read<T>(JsonObject? m, ListLayout<T> fallback) where T : struct, Enum => ListLayout<T>.FromJson(m, fallback);
}
