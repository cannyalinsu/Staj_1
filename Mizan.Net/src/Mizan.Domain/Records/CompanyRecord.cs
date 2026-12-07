using System.Text.Json;

namespace Mizan.Domain.Records;

/// <summary>Firmanın yan defter kayıtları (mobil uygulamadaki demirbaş, personel, cari hareket).</summary>
public enum RecordKind
{
    Asset,
    Employee,
    Move,
}

/// <summary>
/// Firmaya ait yan kayıt. İçerik mobil uygulamanın modelidir (JSON nesnesi); sunucu yapısını yorumlamaz, boyutunu
/// ve biçimini denetler. Kimliği istemci verir (çevrimdışı eklenip sonra gönderilebilir); aynı kimlik başka firmaya
/// ya da türe taşınamaz. Firmayı gören herkes (büro, atanan çalışan, mükellef) okur ve yazar.
/// </summary>
public sealed class CompanyRecord
{
    /// <summary>Bir kaydın en büyük boyutu (UTF-8 bayt). Personel ya da hareket kaydı birkaç yüz bayttır.</summary>
    public const int MaxBytes = 16 * 1024;

    /// <summary>Firma ve tür başına en çok kayıt (disk ve liste boyutu sınırı).</summary>
    public const int MaxPerKind = 5000;

    private CompanyRecord(Guid id, Guid companyId, RecordKind kind)
    {
        Id = id;
        CompanyId = companyId;
        Kind = kind;
    }

    public Guid Id { get; private set; }
    public Guid CompanyId { get; private set; }
    public RecordKind Kind { get; private set; }
    public string Data { get; private set; } = "{}";
    public DateTimeOffset UpdatedAt { get; private set; }

    /// <summary>Son yazan (kişi silinse de kayıt kalır: yabancı anahtar yok).</summary>
    public Guid UpdatedBy { get; private set; }

    public static CompanyRecord Create(Guid id, Guid companyId, RecordKind kind, string data, Guid by, DateTimeOffset now)
    {
        if (id == Guid.Empty) throw new DomainException("Kayıt kimliği boş olamaz.");
        if (!Enum.IsDefined(kind)) throw new DomainException("Bilinmeyen kayıt türü.");
        var record = new CompanyRecord(id, companyId, kind);
        record.Replace(data, by, now);
        return record;
    }

    public void Replace(string data, Guid by, DateTimeOffset now)
    {
        Data = Validate(data);
        UpdatedBy = by;
        UpdatedAt = now;
    }

    /// <summary>JSON nesnesi ve en çok <see cref="MaxBytes"/>; değilse <see cref="DomainException"/>.</summary>
    public static string Validate(string data)
    {
        ArgumentNullException.ThrowIfNull(data);
        if (System.Text.Encoding.UTF8.GetByteCount(data) > MaxBytes) throw new DomainException("Kayıt çok büyük (en çok 16 KB).");
        try
        {
            using var json = JsonDocument.Parse(data, new JsonDocumentOptions { MaxDepth = 16 });
            if (json.RootElement.ValueKind != JsonValueKind.Object) throw new DomainException("Kayıt bir JSON nesnesi olmalı.");
        }
        catch (JsonException)
        {
            throw new DomainException("Kayıt geçerli JSON değil.");
        }
        return data;
    }
}
