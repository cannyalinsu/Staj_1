namespace Mizan.Domain.Offices;

/// <summary>Büronun firmadan aldığı aylık hizmet ücreti (müşavirlik ücreti). Yalnız büro sahibi görür ve yönetir.</summary>
public sealed class ClientFee
{
    public const decimal AmountMax = 1_000_000_000m;

    private ClientFee() { }

    /// <summary>Firma başına tek plan (birincil anahtar).</summary>
    public Guid CompanyId { get; private set; }

    /// <summary>Aylık ücret (KDV dahil, faturadaki tutar).</summary>
    public decimal Amount { get; private set; }

    /// <summary>İlk tahakkuk ayı (ayın ilk günü).</summary>
    public DateOnly Since { get; private set; }

    public static ClientFee Create(Guid companyId, decimal amount, DateOnly since)
    {
        var fee = new ClientFee { CompanyId = companyId };
        fee.Change(amount, since);
        return fee;
    }

    public void Change(decimal amount, DateOnly since)
    {
        if (amount <= 0 || amount > AmountMax) throw new DomainException("Aylık ücret sıfırdan büyük olmalı.");
        Amount = Math.Round(amount, 2, MidpointRounding.AwayFromZero);
        Since = new DateOnly(since.Year, since.Month, 1);
    }
}

public enum FeeKind
{
    /// <summary>Tahakkuk (borç): firmanın ödemesi gereken.</summary>
    Charge,
    /// <summary>Tahsilat (alacak): firmanın ödediği.</summary>
    Payment,
}

/// <summary>
/// Firmanın ücret hesabındaki hareket. Aylık tahakkuk <see cref="Period"/> taşır (firma ve ay başına tek; iki kez
/// tahakkuk edilmez); elle tahakkuk ve tahsilatta dönem yok. Bakiye = tahakkuk − tahsilat.
/// </summary>
public sealed class FeeEntry
{
    public const int NoteMax = 200;
    public const decimal AmountMax = 1_000_000_000m;

    private FeeEntry() { }

    public Guid Id { get; private set; }
    public Guid CompanyId { get; private set; }
    public FeeKind Kind { get; private set; }
    public DateOnly Date { get; private set; }
    public decimal Amount { get; private set; }
    public string Note { get; private set; } = "";

    /// <summary>Aylık tahakkukun ayı (ayın ilk günü); elle harekette null.</summary>
    public DateOnly? Period { get; private set; }

    public Guid CreatedBy { get; private set; }
    public DateTimeOffset CreatedAt { get; private set; }

    public static FeeEntry Create(Guid companyId, FeeKind kind, DateOnly date, decimal amount, string? note, Guid userId, DateTimeOffset now,
        DateOnly? period = null)
    {
        if (amount <= 0 || amount > AmountMax) throw new DomainException("Tutar sıfırdan büyük olmalı.");
        if (date.Year is < 2000 or > 2100) throw new DomainException("Tarih geçersiz.");
        return new FeeEntry
        {
            Id = Guid.NewGuid(), CompanyId = companyId, Kind = kind, Date = date,
            Amount = Math.Round(amount, 2, MidpointRounding.AwayFromZero), Note = Text.Optional(note, NoteMax, "Açıklama"),
            Period = period is { } p ? new DateOnly(p.Year, p.Month, 1) : null, CreatedBy = userId, CreatedAt = now,
        };
    }

    /// <summary>Hareketlerin bakiyesi: pozitifse firma borçlu.</summary>
    public static decimal Balance(IEnumerable<FeeEntry> entries) =>
        entries.Sum(e => e.Kind == FeeKind.Charge ? e.Amount : -e.Amount);
}
