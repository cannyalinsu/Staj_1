using System.Globalization;
using Mizan.Domain.Records;
using Mizan.Web.Documents;

namespace Mizan.Web.Records;

/// <summary>
/// Yan kayıt formu (demirbaş, personel, cari). Tüm alanlar metin: sunucu ayrıştırır, hata listesi gösterilir.
/// Tutar Türkçe biçimde (1.234,56), tarih yyyy-MM-dd. Doğrulamanın asıl yeri <see cref="RecordWriter"/>.
/// </summary>
public sealed class RecordForm
{
    /// <summary>Formun açıldığı andaki kayıt sürümü (UpdatedAt UTC tick); yeni kayıtta boş.</summary>
    public long? Stamp { get; set; }

    public string? Name { get; set; }
    public string? Amount { get; set; }
    public string? Date { get; set; }

    // Demirbaş
    public string? Life { get; set; }
    public string? Method { get; set; }

    // Personel
    public string? Tckn { get; set; }
    public string? Title { get; set; }
    public string? End { get; set; }
    public string? Incentive { get; set; }

    // Cari
    public string? Kind { get; set; }
    public string? MoveMethod { get; set; }
    public string? TaxId { get; set; }
    public string? Due { get; set; }
    public string? Ref { get; set; }
    public string? Status { get; set; }
    public string? SettledAt { get; set; }
    public string? Note { get; set; }

    public static RecordForm New(DateOnly today) => new()
    {
        Date = Iso(today), Method = "straight", Incentive = "standard", Kind = "collection", MoveMethod = "bank", Status = "open",
    };

    public static RecordForm From(AssetEntry a, long stamp) => new()
    {
        Stamp = stamp, Name = a.Name, Amount = Text(a.Cost), Date = Iso(a.Date), Life = a.Life.ToString(CultureInfo.InvariantCulture),
        Method = a.Method == DepreciationMethod.Declining ? "declining" : "straight",
    };

    public static RecordForm From(EmployeeEntry e, long stamp) => new()
    {
        Stamp = stamp, Name = e.Name, Tckn = e.Tckn, Title = e.Title, Amount = Text(e.Gross), Date = Iso(e.Start),
        End = e.End is { } end ? Iso(end) : null,
        Incentive = e.Incentive switch { Domain.Records.Incentive.Standard => "standard", Domain.Records.Incentive.Manufacturing => "manufacturing", _ => "none" },
    };

    public static RecordForm From(MoveEntry m, long stamp) => new()
    {
        Stamp = stamp, Name = m.PartyName, TaxId = m.PartyTaxId, Amount = Text(m.Amount), Date = Iso(m.Date),
        Kind = m.Kind == MoveKind.Payment ? "payment" : "collection",
        MoveMethod = m.Method switch { Domain.Records.MoveMethod.Cash => "cash", Domain.Records.MoveMethod.Cheque => "cheque", Domain.Records.MoveMethod.Note => "note", _ => "bank" },
        Due = m.Due is { } d ? Iso(d) : null, Ref = m.Ref,
        Status = m.Status switch { PaperStatus.Settled => "settled", PaperStatus.Bounced => "bounced", _ => "open" },
        SettledAt = m.SettledAt is { } s ? Iso(s) : null, Note = m.Note,
    };

    public AssetEntry? ToAsset(Guid id, List<string> errors)
    {
        var date = RequiredDate(Date, "Alış tarihi", errors);
        var cost = RequiredAmount(Amount, "Maliyet", errors);
        if (!int.TryParse(Life?.Trim(), NumberStyles.None, CultureInfo.InvariantCulture, out var life)) errors.Add("Faydalı ömrü yıl olarak yazın.");
        return errors.Count == 0
            ? new AssetEntry(id, Name ?? "", cost!.Value, date!.Value, life, Method == "declining" ? DepreciationMethod.Declining : DepreciationMethod.Straight)
            : null;
    }

    public EmployeeEntry? ToEmployee(Guid id, List<string> errors)
    {
        var start = RequiredDate(Date, "Giriş tarihi", errors);
        var end = OptionalDate(End, "Çıkış tarihi", errors);
        var gross = RequiredAmount(Amount, "Aylık brüt", errors);
        var incentive = Incentive switch
        {
            "none" => Domain.Records.Incentive.None,
            "manufacturing" => Domain.Records.Incentive.Manufacturing,
            _ => Domain.Records.Incentive.Standard,
        };
        return errors.Count == 0
            ? new EmployeeEntry(id, Name ?? "", Tckn?.Trim() ?? "", Title ?? "", gross!.Value, start!.Value, end, incentive)
            : null;
    }

    public MoveEntry? ToMove(Guid id, List<string> errors)
    {
        var date = RequiredDate(Date, "Tarih", errors);
        var due = OptionalDate(Due, "Vade", errors);
        var settled = OptionalDate(SettledAt, "Kapanış tarihi", errors);
        var amount = RequiredAmount(Amount, "Tutar", errors);
        var method = MoveMethod switch
        {
            "cash" => Domain.Records.MoveMethod.Cash,
            "cheque" => Domain.Records.MoveMethod.Cheque,
            "note" => Domain.Records.MoveMethod.Note,
            _ => Domain.Records.MoveMethod.Bank,
        };
        var status = Status switch { "settled" => PaperStatus.Settled, "bounced" => PaperStatus.Bounced, _ => PaperStatus.Open };
        return errors.Count == 0
            ? new MoveEntry(id, Kind == "payment" ? MoveKind.Payment : MoveKind.Collection, method, Name ?? "",
                string.IsNullOrWhiteSpace(TaxId) ? null : TaxId.Trim(), date!.Value, amount!.Value, due, Ref ?? "", status, settled, Note ?? "")
            : null;
    }

    private static DateOnly? RequiredDate(string? text, string label, List<string> errors)
    {
        if (string.IsNullOrWhiteSpace(text))
        {
            errors.Add($"{label} boş olamaz.");
            return null;
        }
        return OptionalDate(text, label, errors);
    }

    private static DateOnly? OptionalDate(string? text, string label, List<string> errors)
    {
        if (string.IsNullOrWhiteSpace(text)) return null;
        if (DateOnly.TryParseExact(text.Trim(), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d)
            && d.Year is >= 1950 and <= 2100) return d;
        errors.Add($"{label} geçersiz.");
        return null;
    }

    private static decimal? RequiredAmount(string? text, string label, List<string> errors)
    {
        if (!MemberDocumentForm.TryParseAmount(text, out var v))
        {
            errors.Add($"{label} tutarını 1.234,56 biçiminde yazın.");
            return null;
        }
        if (v is null) errors.Add($"{label} boş olamaz.");
        return v;
    }

    private static string Iso(DateOnly d) => d.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);

    private static string Text(decimal d) => d.ToString("#,##0.00", CultureInfo.GetCultureInfo("tr-TR"));
}
