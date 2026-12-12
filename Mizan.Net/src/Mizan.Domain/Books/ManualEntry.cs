using System.Globalization;
using System.Text.RegularExpressions;
using Mizan.Domain.Documents;

namespace Mizan.Domain.Books;

/// <summary>Elle fişin bir satırı: borç ya da alacak (ikisi birden değil).</summary>
public sealed record ManualLine(string Account, decimal Debit, decimal Credit, string Note)
{
    public Entry ToEntry() => new(Account, Debit, Credit, Note.Length == 0 ? null : Note);
}

/// <summary>Fişin türü. Elle fiş dışındakileri dönem sonu işlemi üretir; tek tek değişmez, yalnız dönem sonu geri alınarak silinir.</summary>
public enum ManualKind
{
    /// <summary>Müşavirin girdiği fiş (bankadan dönüşen ve kur değerlemesi de).</summary>
    Manual = 0,

    /// <summary>Yıl sonu kayıtları (31.12): yansıtma, gelir tablosu hesaplarının 690'a kapanışı, dönem sonucunun 590/591'e devri.</summary>
    YearEnd = 1,

    /// <summary>Kapanış fişi (31.12): bilanço hesapları sıfırlanır.</summary>
    Closing = 2,

    /// <summary>Açılış fişi (ertesi yılın 1 Ocak'ı): kapanışın tersi.</summary>
    Opening = 3,
}

/// <summary>
/// Müşavirin elle girdiği yevmiye fişi (mahsup, açılış, düzeltme, banka masrafı...). Belgeden önerilen kayıtların
/// yanında deftere girer. Kural: en az iki satır, her satır yalnız borç ya da yalnız alacak, toplam borç = toplam alacak.
/// Hesap kodu Tekdüzen ana hesabı (3 hane) ya da alt hesabı (<c>100.01</c>, <c>320.01.005</c>).
/// </summary>
public sealed partial class ManualEntry
{
    public const int DescriptionMax = 500;
    public const int NoteMax = 200;
    public const int LinesMax = 200;

    /// <summary>Dönem sonu fişinde en çok satır (kapanış/açılış her bakiyeli alt hesaba bir satır).</summary>
    public const int SystemLinesMax = 10_000;

    /// <summary>Bir satırın en büyük tutarı (veritabanı sütunu 18,2).</summary>
    public const decimal AmountMax = 999_999_999_999.99m;

    private List<ManualLine> _lines = [];

    private ManualEntry(Guid id, Guid companyId, Guid createdBy, DateTimeOffset createdAt)
    {
        Id = id;
        CompanyId = companyId;
        CreatedBy = createdBy;
        CreatedAt = createdAt;
        UpdatedAt = createdAt;
    }

    public Guid Id { get; private set; }
    public Guid CompanyId { get; private set; }
    public ManualKind Kind { get; private set; }
    public DateOnly Date { get; private set; }
    public string Description { get; private set; } = "";
    public IList<ManualLine> Lines => _lines.AsReadOnly();
    public decimal Total => Money.R2(_lines.Sum(l => l.Debit));

    /// <summary>Ekleyen (kişi silinse de fiş kalır: yabancı anahtar yok).</summary>
    public Guid CreatedBy { get; private set; }
    public DateTimeOffset CreatedAt { get; private set; }
    public DateTimeOffset UpdatedAt { get; private set; }

    /// <exception cref="DomainException">Satırlar ya da açıklama geçersiz, borç alacağa eşit değil.</exception>
    public static ManualEntry Create(Guid companyId, DateOnly date, string description, IEnumerable<ManualLine> lines,
        Guid userId, DateTimeOffset now)
    {
        var entry = new ManualEntry(Guid.CreateVersion7(now), companyId, userId, now);
        entry.Update(date, description, lines, now);
        return entry;
    }

    /// <summary>Dönem sonu işleminin ürettiği fiş (<see cref="ManualKind.Manual"/> dışında bir tür).</summary>
    /// <exception cref="DomainException">Satırlar geçersiz ya da borç alacağa eşit değil.</exception>
    public static ManualEntry CreateSystem(ManualKind kind, Guid companyId, DateOnly date, string description,
        IEnumerable<ManualLine> lines, Guid userId, DateTimeOffset now)
    {
        if (kind == ManualKind.Manual || !Enum.IsDefined(kind)) throw new ArgumentOutOfRangeException(nameof(kind));
        var entry = new ManualEntry(Guid.CreateVersion7(now), companyId, userId, now) { Kind = kind };
        entry.Set(date, description, Validate(lines, SystemLinesMax), now);
        return entry;
    }

    /// <exception cref="DomainException">Satırlar ya da açıklama geçersiz, borç alacağa eşit değil ya da dönem sonu fişi.</exception>
    public void Update(DateOnly date, string description, IEnumerable<ManualLine> lines, DateTimeOffset now)
    {
        ArgumentNullException.ThrowIfNull(lines);
        if (Kind != ManualKind.Manual) throw SystemEntry();
        Set(date, description, Validate(lines), now);
    }

    /// <summary>Dönem sonu fişi tek tek değiştirilmez ya da silinmez.</summary>
    public static DomainException SystemEntry() =>
        new("Bu fiş yıl sonu kapanışının parçası; tek tek değiştirilemez. Dönem sonu sayfasından kapanışı geri alın.");

    private void Set(DateOnly date, string description, List<ManualLine> clean, DateTimeOffset now)
    {
        if (date.Year < 2000 || date.Year > 2100) throw new DomainException("Fiş tarihi geçersiz.");
        Date = date;
        Description = Text.Required(description, DescriptionMax, "Fiş açıklaması");
        _lines = clean;
        UpdatedAt = now;
    }

    /// <summary>Satırları denetler ve düzenler (boş satırlar atılır, tutarlar kuruşa yuvarlanmaz: kuruştan küçük reddedilir).</summary>
    public static List<ManualLine> Validate(IEnumerable<ManualLine> lines, int linesMax = LinesMax)
    {
        ArgumentNullException.ThrowIfNull(lines);
        var output = new List<ManualLine>();
        var row = 0;
        foreach (var l in lines)
        {
            row++;
            var account = l.Account?.Trim() ?? "";
            var note = l.Note?.Trim() ?? "";
            if (account.Length == 0 && l.Debit == 0 && l.Credit == 0 && note.Length == 0) continue;   // boş satır
            if (!AccountCode().IsMatch(account))
                throw new DomainException($"{row}. satır: hesap kodu geçersiz (ör. 100, 102.01, 320.01.005).");
            if (l.Debit < 0 || l.Credit < 0) throw new DomainException($"{row}. satır: tutar eksi olamaz.");
            if ((l.Debit > 0) == (l.Credit > 0)) throw new DomainException($"{row}. satır: yalnız borç ya da yalnız alacak yazılmalı.");
            var amount = l.Debit + l.Credit;
            if (amount > AmountMax) throw new DomainException($"{row}. satır: tutar çok büyük.");
            if (amount != Money.R2(amount)) throw new DomainException($"{row}. satır: tutar en çok iki ondalık (kuruş) olabilir.");
            output.Add(new ManualLine(account, l.Debit, l.Credit, Text.Optional(note, NoteMax, $"{row}. satır açıklaması")));
        }
        if (output.Count < 2) throw new DomainException("Fişte en az iki satır (bir borç, bir alacak) olmalı.");
        if (output.Count > linesMax) throw new DomainException($"Fişte en çok {linesMax} satır olabilir.");
        var debit = output.Sum(l => l.Debit);
        var credit = output.Sum(l => l.Credit);
        if (debit != credit)
        {
            var tr = CultureInfo.GetCultureInfo("tr-TR");
            throw new DomainException(
                $"Borç ({debit.ToString("N2", tr)}) alacağa ({credit.ToString("N2", tr)}) eşit değil; fark {Math.Abs(debit - credit).ToString("N2", tr)}.");
        }
        return output;
    }

    /// <summary>Geçerli hesap kodu mu (<c>100</c>, <c>102.01</c>, <c>320.01.005</c>).</summary>
    public static bool IsAccountCode(string? code) => code is not null && AccountCode().IsMatch(code);

    /// <summary>Hesap kodu: 1-9 ile başlayan üç haneli ana hesap, isteğe bağlı en çok üç alt düzey (1-5 hane).</summary>
    [GeneratedRegex(@"^[1-9][0-9]{2}(\.[0-9]{1,5}){0,3}$")]
    private static partial Regex AccountCode();
}
