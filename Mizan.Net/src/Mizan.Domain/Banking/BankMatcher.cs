using System.Text.RegularExpressions;
using Mizan.Domain.Documents;

namespace Mizan.Domain.Banking;

/// <summary>Eşleştirmede bakılan belge bilgisi (taslak ve ret dışı belgeler).</summary>
public sealed record DocumentCandidate(
    Guid Id, DateOnly Day, decimal Total, bool IsSale, Payment Payment, string? PartyName, string? PartyTaxId, string? Number);

public enum SuggestionKind
{
    /// <summary>Öneri yok; hesabı müşavir yazar.</summary>
    None,

    /// <summary>Veresiye belgenin ödemesi/tahsilatı: 320 ya da 120.</summary>
    Document,

    /// <summary>Belge "banka ile ödendi" diye zaten 102'ye kayıtlı; hareket yoksayılmalı (yoksa çift kayıt).</summary>
    AlreadyPosted,

    /// <summary>Aynı açıklamalı önceki hareket bu hesaba işlenmişti.</summary>
    Learned,

    /// <summary>Açıklamadaki kelimeden (masraf, SGK, vergi...).</summary>
    Keyword,
}

/// <summary>Karşı hesap önerisi. <see cref="Sure"/>: listede kendiliğinden seçilecek kadar güvenilir.</summary>
public sealed record BankSuggestion(SuggestionKind Kind, string? Account, Guid? DocumentId, string Reason, bool Sure)
{
    public static readonly BankSuggestion Empty = new(SuggestionKind.None, null, null, "", false);
}

/// <summary>
/// Banka hareketine karşı hesap önerir. Sıra: belge (tutar aynı, yön aynı, tarih yakın; VKN, belge no ya da unvan
/// açıklamada geçiyorsa güçlü), önceki işleme (aynı açıklama kökü), anahtar kelime. Bir belge en çok bir harekete
/// verilir: <see cref="Suggest"/> sırayla çağrılır, verilen belge sonrakilere önerilmez.
/// </summary>
public sealed partial class BankMatcher
{
    /// <summary>Hareket belge tarihinden en çok bu kadar gün önce olabilir (ön ödeme, tarih yazım farkı).</summary>
    public const int DaysBefore = 7;

    /// <summary>Hareket belge tarihinden en çok bu kadar gün sonra olabilir (vadeli ödeme).</summary>
    public const int DaysAfter = 120;

    private readonly List<DocumentCandidate> _documents;
    private readonly IReadOnlyDictionary<string, string> _learned;
    private readonly PostingConfig _config;
    private readonly HashSet<Guid> _used = [];

    /// <param name="documents">Henüz bir harekete bağlanmamış belgeler.</param>
    /// <param name="learned">Açıklama kökü (<see cref="Stem"/>) → daha önce işlendiği karşı hesap.</param>
    public BankMatcher(IEnumerable<DocumentCandidate> documents, IReadOnlyDictionary<string, string> learned, PostingConfig? config = null)
    {
        ArgumentNullException.ThrowIfNull(documents);
        ArgumentNullException.ThrowIfNull(learned);
        _documents = [.. documents.Where(d => d.Total > 0 && d.Payment is Payment.Bank or Payment.Credit)];
        _learned = learned;
        _config = config ?? new PostingConfig();
    }

    public BankSuggestion Suggest(DateOnly date, string description, decimal amount)
    {
        ArgumentNullException.ThrowIfNull(description);
        if (amount == 0) return BankSuggestion.Empty;
        var norm = StatementTable.Norm(description);
        var incoming = amount > 0;

        var doc = BestDocument(date, norm, incoming, Math.Abs(amount), out var signal, out var count);
        if (doc is not null)
        {
            _used.Add(doc.Id);
            var who = string.IsNullOrWhiteSpace(doc.PartyName) ? (doc.IsSale ? "satış" : "alış") : doc.PartyName;
            var why = signal > 0 ? "VKN, belge no ya da unvan açıklamada geçiyor" : "tutar ve tarih tutuyor";
            var sure = signal > 0 || count == 1;
            if (doc.Payment == Payment.Bank)
                return new(SuggestionKind.AlreadyPosted, null, doc.Id,
                    $"{who} belgesi ({doc.Day:dd.MM.yyyy}) bankadan ödendi diye zaten 102'ye kayıtlı; yoksayın ({why}).", sure);
            return new(SuggestionKind.Document, incoming ? "120" : "320", doc.Id,
                $"{who} {(incoming ? "tahsilatı" : "ödemesi")}, belge {doc.Day:dd.MM.yyyy} ({why}).", sure);
        }

        if (_learned.TryGetValue(Stem(description), out var learned))
            return new(SuggestionKind.Learned, learned, null, "Aynı açıklamalı önceki hareket bu hesaba işlendi.", true);

        foreach (var rule in Rules)
        {
            if (rule.Incoming != incoming || !rule.Words.Any(w => Has(norm, w))) continue;
            return new(SuggestionKind.Keyword, rule.Account ?? _config.CardAccount, null, rule.Reason, false);
        }
        return BankSuggestion.Empty;
    }

    private DocumentCandidate? BestDocument(DateOnly date, string norm, bool incoming, decimal amount, out int signal, out int count)
    {
        DocumentCandidate? best = null;
        var bestScore = double.MinValue;
        signal = 0;
        count = 0;
        var digits = Digits().Replace(norm, " ");
        foreach (var d in _documents)
        {
            if (d.IsSale != incoming || d.Total != amount || _used.Contains(d.Id)) continue;
            var days = date.DayNumber - d.Day.DayNumber;
            if (days < -DaysBefore || days > DaysAfter) continue;
            count++;
            var s = 0;
            if (d.PartyTaxId is { Length: >= 10 } vkn && Has(digits, vkn)) s += 4;
            if (!string.IsNullOrWhiteSpace(d.Number) && StatementTable.Norm(d.Number) is { Length: >= 3 } no && norm.Contains(no, StringComparison.Ordinal)) s += 3;
            if (FirstWord(d.PartyName) is { } word && Has(norm, word)) s += 2;
            var score = s - (Math.Abs(days) / 365.0);
            if (score > bestScore)
            {
                best = d;
                bestScore = score;
                signal = s;
            }
        }
        return best;
    }

    /// <summary>Unvanın ilk anlamlı kelimesi (4 harften uzun, şirket türü değil).</summary>
    private static string? FirstWord(string? party)
    {
        foreach (var w in StatementTable.Norm(party).Split(' '))
            if (w.Length >= 4 && w is not ("LTD" or "STI" or "SIRKETI" or "TICARET" or "SANAYI" or "LIMITED" or "ANONIM"))
                return w;
        return null;
    }

    /// <summary>Kelime sınırıyla geçiyor mu (normalleştirilmiş metinde kelimeler tek boşlukla ayrılır).</summary>
    private static bool Has(string norm, string word) =>
        $" {norm} ".Contains($" {word} ", StringComparison.Ordinal);

    /// <summary>
    /// Açıklama kökü: rakam içeren ve tek harfli kelimeler atılır, ilk dört kelime. "EFT ÜCRETİ 12345" ile
    /// "EFT ÜCRETİ 67890" aynı köke düşer.
    /// </summary>
    public static string Stem(string description)
    {
        var words = StatementTable.Norm(description).Split(' ', StringSplitOptions.RemoveEmptyEntries)
            .Where(w => w.Length > 1 && !w.Any(char.IsAsciiDigit))
            .Take(4);
        return string.Join(' ', words);
    }

    private sealed record Rule(bool Incoming, string[] Words, string? Account, string Reason);

    /// <summary>Sıra önemli: ilk tutan kural geçerli. Hesap null ise kredi kartı hesabı (<see cref="PostingConfig.CardAccount"/>).</summary>
    private static readonly Rule[] Rules =
    [
        new(false, ["KREDI KARTI", "KART BORCU", "KART ODEME", "KK ODEME"], null, "Kredi kartı borcu ödemesi."),
        new(false, ["SGK", "SOSYAL GUVENLIK", "SSK", "BAGKUR"], "361", "Sigorta primi ödemesi."),
        new(false, ["MAAS", "UCRET ODEMESI", "PERSONEL ODEME", "BORDRO"], "335", "Personel ücreti ödemesi."),
        new(false, ["VERGI", "GIB", "KDV", "MUHTASAR", "STOPAJ", "GELIR IDARESI", "VERGI DAIRESI"], "360", "Vergi ödemesi."),
        new(false, ["FAIZ", "KREDI FAIZI"], "780", "Faiz gideri."),
        new(false, ["KOMISYON", "MASRAF", "MASRAFI", "UCRETI", "BSMV", "HESAP ISLETIM", "KESINTI"], "770", "Banka masrafı (genel yönetim gideri)."),
        new(true, ["POS", "UYE ISYERI", "KART SATIS", "SANAL POS"], "108", "Kartlı satış tahsilatı (POS)."),
        new(true, ["FAIZ", "MEVDUAT", "NEMA"], "642", "Faiz geliri."),
    ];

    [GeneratedRegex(@"[^0-9]+")]
    private static partial Regex Digits();
}
