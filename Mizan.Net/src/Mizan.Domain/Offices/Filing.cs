using Mizan.Domain.Books;
using Mizan.Domain.Companies;

namespace Mizan.Domain.Offices;

/// <summary>Büronun takip ettiği beyan ve bildirimler (gönderim GİB'de; burada yalnız "verildi" işareti).</summary>
public enum FilingKind
{
    /// <summary>KDV-1, aylık.</summary>
    Vat,
    /// <summary>Muhtasar ve prim hizmet beyannamesi, aylık.</summary>
    Withholding,
    /// <summary>Form Ba-Bs, aylık (serbest meslekte yok).</summary>
    BaBs,
    /// <summary>Geçici vergi, Mart/Haziran/Eylül dönemleri.</summary>
    Provisional,
    /// <summary>Yıllık gelir ya da kurumlar vergisi, Aralık dönemi (ertesi yıl verilir).</summary>
    Annual,
}

public enum FilingState
{
    Filed,
    NotRequired,
}

/// <summary>
/// Bir firmanın bir dönemdeki beyanının durumu. Dönem ayın ilk günü: aylıklarda o ay, geçici vergide çeyreğin son ayı,
/// yıllıkta Aralık. Kayıt yoksa "bekliyor"dur. Firma başına tür ve dönem tek kayıt.
/// </summary>
public sealed class Filing
{
    public const int NoteMax = 300;

    private Filing() { }

    public Guid Id { get; private set; }
    public Guid CompanyId { get; private set; }
    public FilingKind Kind { get; private set; }
    public DateOnly Period { get; private set; }
    public FilingState State { get; private set; }

    /// <summary>Verildiği gün (yalnız <see cref="FilingState.Filed"/>).</summary>
    public DateOnly? FiledOn { get; private set; }

    public string Note { get; private set; } = "";
    public Guid UpdatedBy { get; private set; }
    public DateTimeOffset UpdatedAt { get; private set; }

    public static Filing Create(Guid companyId, FilingKind kind, DateOnly period, Guid userId, DateTimeOffset now) => new()
    {
        Id = Guid.NewGuid(), CompanyId = companyId, Kind = kind, Period = new DateOnly(period.Year, period.Month, 1),
        UpdatedBy = userId, UpdatedAt = now,
    };

    public void Set(FilingState state, DateOnly? filedOn, string? note, Guid userId, DateTimeOffset now)
    {
        if (state == FilingState.Filed && filedOn is null) throw new DomainException("Verildiği günü yazın.");
        if (filedOn is { } d && d < Period) throw new DomainException("Beyan, döneminden önce verilemez.");
        State = state;
        FiledOn = state == FilingState.Filed ? filedOn : null;
        Note = Text.Optional(note, NoteMax, "Not");
        UpdatedBy = userId;
        UpdatedAt = now;
    }
}

/// <summary>Hangi dönemde hangi beyan var ve son günü (<see cref="TaxCalendar.Deadlines"/> ile aynı kurallar).</summary>
public static class FilingRules
{
    /// <summary><paramref name="period"/> ayına ait, firmanın defter türüne uyan beyanlar.</summary>
    public static IReadOnlyList<FilingKind> KindsFor(DateOnly period, BookType book)
    {
        var kinds = new List<FilingKind> { FilingKind.Vat, FilingKind.Withholding };
        if (book != BookType.Freelance) kinds.Add(FilingKind.BaBs);
        if (period.Month is 3 or 6 or 9) kinds.Add(FilingKind.Provisional);
        if (period.Month == 12) kinds.Add(FilingKind.Annual);
        return kinds;
    }

    /// <summary>Çizelgenin sütunları: o ayda herhangi bir defter türünde olabilecek beyanlar.</summary>
    public static IReadOnlyList<FilingKind> Columns(DateOnly period) => KindsFor(period, BookType.Balance);

    public static bool Applies(FilingKind kind, DateOnly period, BookType book) => KindsFor(period, book).Contains(kind);

    public static DateOnly Due(FilingKind kind, DateOnly period, BookType book)
    {
        var next = new DateOnly(period.Year, period.Month, 1).AddMonths(1);
        return TaxCalendar.Workday(kind switch
        {
            FilingKind.Vat => new DateOnly(next.Year, next.Month, 28),
            FilingKind.Withholding => new DateOnly(next.Year, next.Month, 26),
            FilingKind.BaBs => TaxCalendar.MonthEnd(next.Year, next.Month),
            FilingKind.Provisional => new DateOnly(period.Year, period.Month + 2, 17),
            _ => book == BookType.Balance ? new DateOnly(period.Year + 1, 4, 30) : new DateOnly(period.Year + 1, 3, 31),
        });
    }

    public static string Label(FilingKind kind) => kind switch
    {
        FilingKind.Vat => "KDV",
        FilingKind.Withholding => "Muhtasar ve prim",
        FilingKind.BaBs => "Ba-Bs",
        FilingKind.Provisional => "Geçici vergi",
        _ => "Yıllık beyan",
    };
}
