using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Records;

namespace Mizan.Domain.Books;

/// <summary>Yan kayıt değişikliği kilitli dönemin defterini değiştiriyor (API 409: telefon değişikliği bırakır, sunucudakini indirir).</summary>
public sealed class RecordLockedException(DateOnly through) : DomainException(
    $"Bu değişiklik {through.ToString("dd.MM.yyyy", System.Globalization.CultureInfo.InvariantCulture)} tarihine kadar kilitli dönemin "
    + "defterini (amortisman, bordro ya da cari kaydı) değiştirir; müşavir kilidi açmadan yapılamaz.")
{
    public DateOnly Through { get; } = through;
}

/// <summary>
/// Yan kayıtlara (demirbaş, personel, cari) dönem kilidi. Kaydın kilitli döneme (kilit gününe kadar) düşen yevmiye
/// satırları (amortisman, bordro, cari hareket) eklemeden, değiştirmeden ya da silmeden önce ve sonra karşılaştırılır:
/// tarih, hesap ve tutar aynı kalmalı. Yevmiyede görünmeyen ama kilitli dönemin listelerini değiştiren kimlik de
/// karşılaştırılır: kilitli cari hareketinin cari anahtarı (vergi no, yoksa ad) ve çek/senet dışında "karşılıksız"
/// işareti (cari hesaptan düşürür), kilitli ayda bordrosu olan çalışanın TCKN'si (muhtasar listesi). Vergi nolu
/// hareketin ve çalışanın adı, not ve açık döneme düşen değişiklik (yeni ay bordrosu, çekin tahsili ya da karşılıksız
/// çıkması, çıkış tarihi) serbest. Okunamayan kayıt satır üretmez.
/// </summary>
public static class RecordLock
{
    private static readonly DateOnly Start = new(2000, 1, 1);

    /// <summary>Kaydın kilitli döneme düşen yevmiye satırları (tarih, hesap, borç, alacak), sıralı.</summary>
    public static IReadOnlyList<(DateOnly Date, string Account, decimal Debit, decimal Credit)> LockedLines(
        Company company, RecordKind kind, Guid id, string? json, DateOnly through)
    {
        ArgumentNullException.ThrowIfNull(company);
        if (json is null || through < Start) return [];
        List<AssetEntry> assets = [];
        List<EmployeeEntry> employees = [];
        List<MoveEntry> moves = [];
        switch (kind)
        {
            case RecordKind.Asset when RecordContent.Asset(id, json) is { } a: assets.Add(a); break;
            case RecordKind.Employee when RecordContent.Employee(id, json) is { } e: employees.Add(e); break;
            case RecordKind.Move when RecordContent.Move(id, json) is { } m: moves.Add(m); break;
            default: return [];
        }
        return [.. Ledger.Journal([], assets, company, new PostingConfig(), Start, through, employees, moves)
            .Select(l => (l.Date, l.Entry.Account, l.Entry.Debit, l.Entry.Credit))
            .Order()];
    }

    /// <summary>Değişiklik (<paramref name="before"/> null: ekleme, <paramref name="after"/> null: silme) kilitli dönemi değiştiriyor mu.</summary>
    public static bool Changes(Company company, RecordKind kind, Guid id, string? before, string? after, DateOnly through)
    {
        var old = LockedLines(company, kind, id, before, through);
        var now = LockedLines(company, kind, id, after, through);
        return !old.SequenceEqual(now)
            || Identity(kind, id, before, through, old.Count > 0) != Identity(kind, id, after, through, now.Count > 0);
    }

    /// <summary>Kilitli dönemin cari ve bordro listelerinde kaydı tanıtan, yevmiyede görünmeyen bilgi; kilit dışındaysa null.</summary>
    private static string? Identity(RecordKind kind, Guid id, string? json, DateOnly through, bool locked)
    {
        if (json is null) return null;
        switch (kind)
        {
            case RecordKind.Move when RecordContent.Move(id, json) is { } m && m.Date <= through:
                // Çek/senedin karşılıksız çıkması kendi tarihinde yevmiyeye girer (orada denetlenir); nakit ve bankada girmez.
                var bounced = !m.IsPaper && m.Status == PaperStatus.Bounced;
                return $"{Cari.PartyKey(m.PartyTaxId, m.PartyName)}|{bounced}";
            case RecordKind.Employee when locked && RecordContent.Employee(id, json) is { } e:
                return e.Tckn.Trim();
            default:
                return null;
        }
    }
}
