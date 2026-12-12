using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using Mizan.Domain.Books;

namespace Mizan.Domain.Banking;

public enum BankLineStatus
{
    /// <summary>İşlenmeyi bekliyor.</summary>
    Pending,

    /// <summary>Elle fişe dönüştü (<see cref="BankLine.ManualEntryId"/>).</summary>
    Posted,

    /// <summary>Deftere girmeyecek (belgeyle zaten kayıtlı, kendi hesapları arası virman...).</summary>
    Ignored,
}

/// <summary>Yüklenen bir ekstre dosyası. Hareketleri <see cref="BankLine"/>; hiçbiri işlenmemişse ekstre silinebilir.</summary>
public sealed class BankStatement
{
    public const int FileNameMax = 200;

    private BankStatement(Guid id, Guid companyId, string account, string fileName, Guid importedBy, DateTimeOffset importedAt)
    {
        Id = id;
        CompanyId = companyId;
        Account = account;
        FileName = fileName;
        ImportedBy = importedBy;
        ImportedAt = importedAt;
    }

    public Guid Id { get; private set; }
    public Guid CompanyId { get; private set; }

    /// <summary>Hareketlerin işleneceği banka hesabı (<c>102</c> ya da alt hesabı).</summary>
    public string Account { get; private set; }

    public string FileName { get; private set; }
    public Guid ImportedBy { get; private set; }
    public DateTimeOffset ImportedAt { get; private set; }
    public DateOnly? FirstDate { get; private set; }
    public DateOnly? LastDate { get; private set; }

    /// <summary>Eklenen (tekrar olmayan) hareket sayısı.</summary>
    public int LineCount { get; private set; }

    /// <exception cref="DomainException">Banka hesabı geçersiz.</exception>
    public static BankStatement Create(Guid companyId, string account, string fileName, Guid userId, DateTimeOffset now)
    {
        var name = Path.GetFileName(fileName ?? "").Trim();
        if (name.Length == 0) name = "ekstre";
        if (name.Length > FileNameMax) name = name[..FileNameMax];
        return new(Guid.CreateVersion7(now), companyId, BankLine.CheckAccount(account), name, userId, now);
    }

    public void SetLines(IReadOnlyCollection<BankLine> lines)
    {
        ArgumentNullException.ThrowIfNull(lines);
        LineCount = lines.Count;
        FirstDate = lines.Count == 0 ? null : lines.Min(l => l.Date);
        LastDate = lines.Count == 0 ? null : lines.Max(l => l.Date);
    }
}

/// <summary>
/// Ekstredeki bir hareket. Müşavir karşı hesabı seçip elle fişe dönüştürür: giriş 102 borç / karşı hesap alacak,
/// çıkış karşı hesap borç / 102 alacak. Aynı hareket ikinci kez yüklenirse <see cref="Fingerprint"/> ile tanınır.
/// </summary>
public sealed partial class BankLine
{
    private BankLine(Guid id, Guid companyId, Guid statementId, string account, int row, DateOnly date, string description,
        decimal amount, decimal? balance, string fingerprint, DateTimeOffset updatedAt)
    {
        Id = id;
        CompanyId = companyId;
        StatementId = statementId;
        Account = account;
        Row = row;
        Date = date;
        Description = description;
        Amount = amount;
        Balance = balance;
        Fingerprint = fingerprint;
        UpdatedAt = updatedAt;
    }

    public Guid Id { get; private set; }
    public Guid CompanyId { get; private set; }
    public Guid StatementId { get; private set; }
    public string Account { get; private set; }

    /// <summary>Dosyadaki satır numarası (aynı gündeki hareketlerin sırası).</summary>
    public int Row { get; private set; }

    public DateOnly Date { get; private set; }
    public string Description { get; private set; }

    /// <summary>Artı giriş, eksi çıkış.</summary>
    public decimal Amount { get; private set; }

    public decimal? Balance { get; private set; }

    /// <summary>Hesap, tarih, tutar, bakiye, açıklama ve dosyadaki aynı hareketlerin sırasının SHA-256'sı (hex).</summary>
    public string Fingerprint { get; private set; }

    public BankLineStatus Status { get; private set; }
    public Guid? ManualEntryId { get; private set; }

    /// <summary>Bağlandığı belge (veresiye belgenin ödemesi ya da zaten 102'ye kayıtlı belge); belge sonrakilere önerilmez.</summary>
    public Guid? DocumentId { get; private set; }

    /// <summary>İşlendiği karşı hesap (sonraki önerilerde "önceki işleme" olarak kullanılır).</summary>
    public string? CounterAccount { get; private set; }

    public DateTimeOffset UpdatedAt { get; private set; }

    public bool IsIncoming => Amount > 0;

    /// <summary>
    /// Ekstrenin hareketlerini oluşturur. Aynı dosyadaki birebir aynı hareketler sıra numarasıyla ayrılır; böylece
    /// örtüşen iki ekstrede ortak hareketler bir kez eklenir, aynı gün iki eşit masraf ise ikisi de kalır.
    /// </summary>
    public static List<BankLine> FromStatement(BankStatement statement, IEnumerable<StatementRow> rows, DateTimeOffset now)
    {
        ArgumentNullException.ThrowIfNull(statement);
        ArgumentNullException.ThrowIfNull(rows);
        var seen = new Dictionary<string, int>(StringComparer.Ordinal);
        var output = new List<BankLine>();
        foreach (var r in rows)
        {
            var key = string.Join('|', statement.Account, r.Date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
                r.Amount.ToString("0.00", CultureInfo.InvariantCulture),
                r.Balance?.ToString("0.00", CultureInfo.InvariantCulture) ?? "", StatementTable.Norm(r.Description));
            seen[key] = seen.TryGetValue(key, out var n) ? n + 1 : 0;
            var hash = Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes($"{key}|{seen[key]}")));
            output.Add(new(Guid.CreateVersion7(now), statement.CompanyId, statement.Id, statement.Account, r.Number, r.Date,
                StatementTable.Description(r.Description), r.Amount, r.Balance, hash, now));
        }
        return output;
    }

    /// <summary>Fiş satırları: giriş 102 borç / karşı alacak; çıkış karşı borç / 102 alacak.</summary>
    /// <exception cref="DomainException">Karşı hesap geçersiz ya da banka hesabının kendisi.</exception>
    public IReadOnlyList<ManualLine> Lines(string counter, string note = "")
    {
        var c = (counter ?? "").Trim();
        if (!ManualEntry.IsAccountCode(c)) throw new DomainException("Karşı hesap kodu geçersiz (ör. 120, 320.01, 770).");
        if (c == Account) throw new DomainException("Karşı hesap banka hesabının kendisi olamaz.");
        var amount = Math.Abs(Amount);
        return IsIncoming
            ? [new ManualLine(Account, amount, 0, ""), new ManualLine(c, 0, amount, note)]
            : [new ManualLine(c, amount, 0, note), new ManualLine(Account, 0, amount, "")];
    }

    /// <exception cref="DomainException">Hareket bekleyen değil.</exception>
    public void MarkPosted(Guid entryId, string counter, Guid? documentId, DateTimeOffset now)
    {
        if (Status != BankLineStatus.Pending) throw new DomainException("Hareket zaten işlenmiş ya da yoksayılmış.");
        Status = BankLineStatus.Posted;
        ManualEntryId = entryId;
        CounterAccount = counter.Trim();
        DocumentId = documentId;
        UpdatedAt = now;
    }

    /// <exception cref="DomainException">Hareket bekleyen değil.</exception>
    public void Ignore(Guid? documentId, DateTimeOffset now)
    {
        if (Status != BankLineStatus.Pending) throw new DomainException("Yalnız bekleyen hareket yoksayılır.");
        Status = BankLineStatus.Ignored;
        DocumentId = documentId;
        UpdatedAt = now;
    }

    /// <summary>Yoksayılanı ya da fişi silineni yeniden bekleyene alır (önceki işleme bilgisi silinir).</summary>
    public void Reopen(DateTimeOffset now)
    {
        Status = BankLineStatus.Pending;
        ManualEntryId = null;
        DocumentId = null;
        CounterAccount = null;
        UpdatedAt = now;
    }

    /// <summary>Banka hesabı: <c>102</c> ya da alt hesabı (<c>102.01</c>).</summary>
    /// <exception cref="DomainException">Geçersiz.</exception>
    public static string CheckAccount(string? account)
    {
        var a = (account ?? "").Trim();
        if (!BankAccount().IsMatch(a)) throw new DomainException("Banka hesabı 102 ya da alt hesabı olmalı (ör. 102.01).");
        return a;
    }

    [GeneratedRegex(@"^102(\.[0-9]{1,5}){0,3}$")]
    private static partial Regex BankAccount();
}
