using System.Text;
using System.Text.Json;
using Mizan.Domain.TaxIds;

namespace Mizan.Domain.Records;

/// <summary>
/// Web panelinde düzenlenen yan kaydı mobil modelin JSON'una yazar (<c>Asset/Employee/Move.toMap</c> ile aynı adlar).
/// Önceki içerikteki bilinmeyen alanlar (yeni mobil sürümün eklediği) ve web'in düzenlemediği bilinen alanlar
/// (<c>docId</c>) korunur; düzenlenen alanlar üstüne yazılır. Tarih, telefonun yaptığı gibi Türkiye saatiyle gece
/// yarısının milisaniyesidir. Geçersiz girdi <see cref="DomainException"/> verir.
/// </summary>
public static class RecordWriter
{
    public const int NameMax = 120;
    public const int TextMax = 500;
    public const int LifeMax = 50;

    private static readonly TimeSpan TurkeyOffset = TimeSpan.FromHours(3);

    public static string Asset(AssetEntry a, Guid companyId, string? existing)
    {
        ArgumentNullException.ThrowIfNull(a);
        Require(a.Name, "Demirbaş adı", NameMax);
        if (a.Cost <= 0 || a.Cost > RecordContent.MaxAmount) throw new DomainException("Maliyet sıfırdan büyük ve en çok 1 trilyon olmalı.");
        if (a.Life is < 1 or > LifeMax) throw new DomainException($"Faydalı ömür 1 ile {LifeMax} yıl arasında olmalı.");
        return Write(existing, w =>
        {
            w.WriteString("companyId", companyId.ToString());
            w.WriteString("name", a.Name.Trim());
            w.WriteNumber("cost", Round(a.Cost));
            w.WriteNumber("date", Ms(a.Date));
            w.WriteNumber("life", a.Life);
            w.WriteString("method", a.Method == DepreciationMethod.Declining ? "declining" : "straight");
        }, "companyId", "name", "cost", "date", "life", "method");
    }

    public static string Employee(EmployeeEntry e, Guid companyId, string? existing)
    {
        ArgumentNullException.ThrowIfNull(e);
        Require(e.Name, "Ad soyad", NameMax);
        var tckn = e.Tckn.Trim();
        if (tckn.Length > 0 && !TaxId.IsValidTckn(tckn)) throw new DomainException("T.C. kimlik numarası geçersiz.");
        Limit(e.Title, "Görev", NameMax);
        if (e.Gross < 0 || e.Gross > RecordContent.MaxAmount) throw new DomainException("Aylık brüt ücret sıfır ya da daha büyük olmalı.");
        if (e.End is { } end && end < e.Start) throw new DomainException("Çıkış tarihi giriş tarihinden önce olamaz.");
        return Write(existing, w =>
        {
            w.WriteString("companyId", companyId.ToString());
            w.WriteString("name", e.Name.Trim());
            w.WriteString("tckn", tckn);
            w.WriteString("title", e.Title.Trim());
            w.WriteNumber("gross", Round(e.Gross));
            w.WriteNumber("start", Ms(e.Start));
            if (e.End is { } d) w.WriteNumber("end", Ms(d));
            else w.WriteNull("end");
            w.WriteString("incentive", e.Incentive switch
            {
                Incentive.Standard => "standard",
                Incentive.Manufacturing => "manufacturing",
                _ => "none",
            });
        }, "companyId", "name", "tckn", "title", "gross", "start", "end", "incentive");
    }

    public static string Move(MoveEntry m, Guid companyId, string? existing)
    {
        ArgumentNullException.ThrowIfNull(m);
        Require(m.PartyName, "Karşı taraf", NameMax);
        var taxId = m.PartyTaxId?.Trim() ?? "";
        if (taxId.Length > 0 && !TaxId.IsValid(taxId)) throw new DomainException("Karşı tarafın VKN/TCKN'si geçersiz.");
        if (m.Amount <= 0 || m.Amount > RecordContent.MaxAmount) throw new DomainException("Tutar sıfırdan büyük ve en çok 1 trilyon olmalı.");
        Limit(m.Ref, "Belge no", NameMax);
        Limit(m.Note, "Not", TextMax);
        var paper = m.IsPaper;
        if (m.Due is { } due && due < m.Date) throw new DomainException("Vade, hareket tarihinden önce olamaz.");
        var status = paper ? m.Status : PaperStatus.Open;
        DateOnly? settled = paper && status != PaperStatus.Open ? m.SettledAt : null;
        if (settled is { } s && s < m.Date) throw new DomainException("Kapanış tarihi, hareket tarihinden önce olamaz.");
        return Write(existing, w =>
        {
            w.WriteString("companyId", companyId.ToString());
            w.WriteString("kind", m.Kind == MoveKind.Payment ? "payment" : "collection");
            w.WriteString("method", m.Method switch
            {
                MoveMethod.Cash => "cash",
                MoveMethod.Cheque => "cheque",
                MoveMethod.Note => "note",
                _ => "bank",
            });
            w.WriteString("partyName", m.PartyName.Trim());
            if (taxId.Length > 0) w.WriteString("partyTaxId", taxId);
            else w.WriteNull("partyTaxId");
            w.WriteNumber("date", Ms(m.Date));
            w.WriteNumber("amount", Round(m.Amount));
            if (m.Due is { } d) w.WriteNumber("due", Ms(d));
            else w.WriteNull("due");
            w.WriteString("ref", m.Ref.Trim());
            w.WriteString("status", status switch { PaperStatus.Settled => "settled", PaperStatus.Bounced => "bounced", _ => "open" });
            if (settled is { } sd) w.WriteNumber("settledAt", Ms(sd));
            else w.WriteNull("settledAt");
            w.WriteString("note", m.Note.Trim());
        }, "companyId", "kind", "method", "partyName", "partyTaxId", "date", "amount", "due", "ref", "status", "settledAt", "note");
    }

    /// <summary>Telefonun <c>DateTime(y, m, d).millisecondsSinceEpoch</c>'i (Türkiye saatiyle gece yarısı).</summary>
    public static long Ms(DateOnly date) =>
        new DateTimeOffset(date.ToDateTime(TimeOnly.MinValue), TurkeyOffset).ToUnixTimeMilliseconds();

    private static decimal Round(decimal d) => Math.Round(d, 2, MidpointRounding.AwayFromZero);

    private static void Require(string? value, string label, int max)
    {
        if (string.IsNullOrWhiteSpace(value)) throw new DomainException($"{label} boş olamaz.");
        Limit(value, label, max);
    }

    private static void Limit(string? value, string label, int max)
    {
        if ((value?.Trim().Length ?? 0) > max) throw new DomainException($"{label} en çok {max} karakter olabilir.");
    }

    /// <summary>Önceki nesnenin yazılmayan alanlarını aynen kopyalar, sonra yeni alanları yazar.</summary>
    private static string Write(string? existing, Action<Utf8JsonWriter> write, params string[] written)
    {
        using var buffer = new MemoryStream();
        using (var w = new Utf8JsonWriter(buffer))
        {
            w.WriteStartObject();
            if (!string.IsNullOrEmpty(existing))
            {
                try
                {
                    using var doc = JsonDocument.Parse(existing, new JsonDocumentOptions { MaxDepth = 16 });
                    if (doc.RootElement.ValueKind == JsonValueKind.Object)
                    {
                        foreach (var p in doc.RootElement.EnumerateObject())
                        {
                            if (Array.IndexOf(written, p.Name) < 0) p.WriteTo(w);
                        }
                    }
                }
                catch (JsonException)
                {
                    // Bozuk önceki içerik: yalnız yeni alanlar yazılır.
                }
            }
            write(w);
            w.WriteEndObject();
        }
        var json = Encoding.UTF8.GetString(buffer.ToArray());
        if (Encoding.UTF8.GetByteCount(json) > CompanyRecord.MaxBytes) throw new DomainException("Kayıt çok büyük.");
        return json;
    }
}
