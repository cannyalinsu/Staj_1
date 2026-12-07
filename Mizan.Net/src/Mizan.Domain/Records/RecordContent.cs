using System.Text.Json;

namespace Mizan.Domain.Records;

/// <summary>Amortisman yöntemi (mobil <c>DepMethod</c>).</summary>
public enum DepreciationMethod { Straight, Declining }

/// <summary>SGK işveren payı teşviki (mobil <c>Incentive</c>).</summary>
public enum Incentive { None, Standard, Manufacturing }

/// <summary>Cari hareketin yönü (mobil <c>MoveKind</c>).</summary>
public enum MoveKind { Collection, Payment }

/// <summary>Ödeme aracı (mobil <c>MoveMethod</c>).</summary>
public enum MoveMethod { Cash, Bank, Cheque, Note }

/// <summary>Çek/senedin durumu (mobil <c>PaperStatus</c>).</summary>
public enum PaperStatus { Open, Settled, Bounced }

public sealed record AssetEntry(Guid Id, string Name, decimal Cost, DateOnly Date, int Life, DepreciationMethod Method);

public sealed record EmployeeEntry(
    Guid Id, string Name, string Tckn, string Title, decimal Gross, DateOnly Start, DateOnly? End, Incentive Incentive);

public sealed record MoveEntry(
    Guid Id, MoveKind Kind, MoveMethod Method, string PartyName, string? PartyTaxId, DateOnly Date, decimal Amount,
    DateOnly? Due, string Ref, PaperStatus Status, DateOnly? SettledAt, string Note)
{
    /// <summary>Çek ya da senet: durumu (portföyde, kapandı, karşılıksız) anlamlıdır.</summary>
    public bool IsPaper => Method is MoveMethod.Cheque or MoveMethod.Note;
}

/// <summary>
/// Mobil uygulamanın yan kayıt JSON'unu okur (<c>Asset/Employee/Move.fromMap</c> ile aynı varsayılanlar).
/// İçeriği istemci yazar: zorunlu alanı eksik ya da türü yanlış kayıt okunamaz (null), istisna atılmaz.
/// Tarihler telefonda Türkiye saatiyle gece yarısı olarak milisaniye tutulur; gün Türkiye saatine göre alınır.
/// </summary>
public static class RecordContent
{
    private static readonly TimeSpan TurkeyOffset = TimeSpan.FromHours(3);

    public static AssetEntry? Asset(Guid id, string json) => Read(json, o =>
        Date(o, "date") is { } date && Money(o, "cost") is { } cost && Int(o, "life") is { } life
            ? new AssetEntry(id, Text(o, "name"), cost, date, life,
                Text(o, "method") == "declining" ? DepreciationMethod.Declining : DepreciationMethod.Straight)
            : null);

    public static EmployeeEntry? Employee(Guid id, string json) => Read(json, o =>
        Date(o, "start") is { } start && Optional(o, "gross") is { } gross
            ? new EmployeeEntry(id, Text(o, "name"), Text(o, "tckn"), Text(o, "title"), gross, start,
                Date(o, "end"), IncentiveOf(o))
            : null);

    public static MoveEntry? Move(Guid id, string json) => Read(json, o =>
        Date(o, "date") is { } date && Optional(o, "amount") is { } amount
            ? new MoveEntry(id,
                Text(o, "kind") == "payment" ? MoveKind.Payment : MoveKind.Collection,
                Text(o, "method") switch { "cash" => MoveMethod.Cash, "cheque" => MoveMethod.Cheque, "note" => MoveMethod.Note, _ => MoveMethod.Bank },
                Text(o, "partyName"),
                o.TryGetProperty("partyTaxId", out var tax) && tax.ValueKind == JsonValueKind.String ? tax.GetString() : null,
                date, amount, Date(o, "due"), Text(o, "ref"),
                Text(o, "status") switch { "settled" => PaperStatus.Settled, "bounced" => PaperStatus.Bounced, _ => PaperStatus.Open },
                Date(o, "settledAt"), Text(o, "note"))
            : null);

    /// <summary>Eski kayıtlar true/false tutuyordu; true ya da alan yoksa eski hesapta 5 puandı.</summary>
    private static Incentive IncentiveOf(JsonElement o)
    {
        if (!o.TryGetProperty("incentive", out var v) || v.ValueKind is JsonValueKind.True or JsonValueKind.Null) return Incentive.Manufacturing;
        return v.ValueKind == JsonValueKind.String
            ? v.GetString() switch { "standard" => Incentive.Standard, "manufacturing" => Incentive.Manufacturing, _ => Incentive.None }
            : Incentive.None;
    }

    private static T? Read<T>(string json, Func<JsonElement, T?> map) where T : class
    {
        try
        {
            using var doc = JsonDocument.Parse(json, new JsonDocumentOptions { MaxDepth = 16 });
            return doc.RootElement.ValueKind == JsonValueKind.Object ? map(doc.RootElement) : null;
        }
        catch (JsonException)
        {
            return null;
        }
    }

    private static string Text(JsonElement o, string name) =>
        o.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString()! : "";

    /// <summary>Tek kayıtta en büyük tutar. Firma ve tür başına en çok 5000 kayıt: toplamları decimal'i taşırmaz.</summary>
    public const decimal MaxAmount = 1_000_000_000_000m;

    /// <summary>Tutar: sayı ve en çok <see cref="MaxAmount"/>. Aşan ya da sayı olmayan tutarlı kayıt okunamaz.</summary>
    private static decimal? Money(JsonElement o, string name) =>
        o.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.Number && v.TryGetDecimal(out var d)
        && Math.Abs(d) <= MaxAmount
            ? Math.Round(d, 2, MidpointRounding.AwayFromZero)
            : null;

    /// <summary>Tutar alanı yoksa ya da null ise 0 (Flutter'daki gibi); varsa geçerli olmalı.</summary>
    private static decimal? Optional(JsonElement o, string name) =>
        !o.TryGetProperty(name, out var v) || v.ValueKind == JsonValueKind.Null ? 0m : Money(o, name);

    private static int? Int(JsonElement o, string name) =>
        o.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.Number && v.TryGetDouble(out var d)
        && d is >= int.MinValue and <= int.MaxValue
            ? (int)d
            : null;

    private static DateOnly? Date(JsonElement o, string name)
    {
        if (!o.TryGetProperty(name, out var v) || v.ValueKind != JsonValueKind.Number || !v.TryGetDouble(out var ms)) return null;
        // DateTimeOffset'in aralığı (0001–9999); dışındaki değer okunamaz.
        if (ms is < -62_135_596_800_000d or > 253_402_289_999_999d) return null; // +3 saat de sığsın
        return DateOnly.FromDateTime(DateTimeOffset.FromUnixTimeMilliseconds((long)ms).ToOffset(TurkeyOffset).DateTime);
    }
}
