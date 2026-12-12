using Mizan.Domain.Companies;

namespace Mizan.Domain.Documents;

/// <summary>Yevmiye satırı önerisi.</summary>
public sealed record Entry(string Account, decimal Debit = 0, decimal Credit = 0, string? Note = null)
{
    public string Name => Posting.NameOf(Account);
}

/// <summary>Kayıt ayarları (müşavir değiştirebilir).</summary>
public sealed record PostingConfig(string KkegAccount = "689", string CardAccount = "309");

/// <summary>Önerilen yevmiye kaydı (Flutter: lib/domain/posting.dart; aynı girdi aynı sonucu vermeli).</summary>
public static class Posting
{
    public static readonly IReadOnlyDictionary<string, string> AccountNames = new Dictionary<string, string>
    {
        ["100"] = "Kasa",
        ["101"] = "Alınan çekler",
        ["102"] = "Bankalar",
        ["103"] = "Verilen çekler ve ödeme emirleri (-)",
        ["108"] = "Diğer hazır değerler (kart)",
        ["120"] = "Alıcılar",
        ["121"] = "Alacak senetleri",
        ["151"] = "Yarı mamuller - üretim",
        ["153"] = "Ticari mallar",
        ["191"] = "İndirilecek KDV",
        ["193"] = "Peşin ödenen vergiler",
        ["255"] = "Demirbaşlar",
        ["257"] = "Birikmiş amortismanlar",
        ["300"] = "Banka kredileri (kart)",
        ["309"] = "Diğer mali borçlar (kart)",
        ["320"] = "Satıcılar",
        ["321"] = "Borç senetleri",
        ["335"] = "Personele borçlar",
        ["360"] = "Ödenecek vergi ve fonlar",
        ["361"] = "Ödenecek sosyal güvenlik kesintileri",
        ["370"] = "Dönem kârı vergi ve diğer yasal yükümlülük karşılıkları",
        ["391"] = "Hesaplanan KDV",
        ["570"] = "Geçmiş yıllar kârları",
        ["580"] = "Geçmiş yıllar zararları (-)",
        ["590"] = "Dönem net kârı",
        ["591"] = "Dönem net zararı (-)",
        ["600"] = "Yurt içi satışlar",
        ["621"] = "Satılan ticari mallar maliyeti (-)",
        ["622"] = "Satılan hizmet maliyeti (-)",
        ["630"] = "Araştırma ve geliştirme giderleri (-)",
        ["631"] = "Pazarlama satış ve dağıtım giderleri (-)",
        ["632"] = "Genel yönetim giderleri (-)",
        ["642"] = "Faiz gelirleri",
        ["646"] = "Kambiyo kârları",
        ["656"] = "Kambiyo zararları (-)",
        ["660"] = "Kısa vadeli borçlanma giderleri (-)",
        ["689"] = "Diğer olağandışı giderler (KKEG)",
        ["690"] = "Dönem kârı veya zararı",
        ["691"] = "Dönem kârı vergi ve diğer yasal yükümlülük karşılıkları (-)",
        ["692"] = "Dönem net kârı veya zararı",
        ["711"] = "Direkt ilk madde ve malzeme yansıtma",
        ["721"] = "Direkt işçilik giderleri yansıtma",
        ["731"] = "Genel üretim giderleri yansıtma",
        ["741"] = "Hizmet üretim maliyeti yansıtma",
        ["751"] = "Araştırma ve geliştirme giderleri yansıtma",
        ["760"] = "Pazarlama satış dağıtım giderleri",
        ["761"] = "Pazarlama satış ve dağıtım giderleri yansıtma",
        ["770"] = "Genel yönetim giderleri",
        ["771"] = "Genel yönetim giderleri yansıtma",
        ["780"] = "Finansman giderleri",
        ["781"] = "Finansman giderleri yansıtma",
        ["900"] = "KKEG (nazım)",
    };

    /// <summary>Hesabın adı; alt hesapta (<c>102.01</c>) ana hesabın adı, bilinmeyen hesapta kodun kendisi.</summary>
    public static string NameOf(string account)
    {
        ArgumentNullException.ThrowIfNull(account);
        if (AccountNames.TryGetValue(account, out var name)) return name;
        var dot = account.IndexOf('.', StringComparison.Ordinal);
        return dot > 0 && AccountNames.TryGetValue(account[..dot], out var main) ? main : account;
    }

    private const decimal Withholding = 0.20m;

    public static string PaymentAccount(Payment payment, PostingConfig config, bool sale = false)
    {
        ArgumentNullException.ThrowIfNull(config);
        return payment switch
        {
            Payment.Cash => "100",
            Payment.Card => sale ? "108" : config.CardAccount,
            Payment.Bank => "102",
            _ => sale ? "120" : "320",
        };
    }

    /// <summary>Önerilen yevmiye kaydı. KDV ayrımı yoksa boş döner.</summary>
    public static IReadOnlyList<Entry> Suggest(Document d, Company company, PostingConfig? config = null)
    {
        ArgumentNullException.ThrowIfNull(d);
        ArgumentNullException.ThrowIfNull(company);
        config ??= new PostingConfig();
        if (d.Lines.Count == 0) return [];
        return d.IsSale ? Sale(d, config) : Purchase(d, company, config);
    }

    private static List<Entry> Purchase(Document d, Company company, PostingConfig config)
    {
        var rules = TaxRules.ForYear(d.Day.Year);
        var @base = d.BaseTotal;
        var vat = d.VatTotal;

        var expense = d.Category.Account();
        if (d.Category == Category.Fixture && @base <= rules.FixtureLimit) expense = "770";

        var entries = new List<Entry>();
        if (d.Category.IsCarExpense() && company.HasCar)
        {
            var allowed = Money.R2(@base * rules.CarExpenseRatio);
            var pct = DocumentChecks.Percent(rules.CarExpenseRatio);
            entries.Add(new(expense, Debit: allowed, Note: $"%{pct} gider"));
            entries.Add(new(config.KkegAccount, Debit: Money.R2(@base - allowed), Note: $"%{100 - pct}"));
        }
        else
        {
            entries.Add(new(expense, Debit: @base));
        }
        if (vat > 0) entries.Add(new("191", Debit: vat));

        var payable = Money.R2(@base + vat);
        if (d.Type == DocType.Freelance)
        {
            var stopaj = Money.R2(@base * Withholding);
            entries.Add(new("360", Credit: stopaj, Note: "Stopaj %20"));
            payable = Money.R2(payable - stopaj);
        }
        entries.Add(new(PaymentAccount(d.Payment, config), Credit: payable));
        return entries;
    }

    /// <summary>Satış: tahsilat / 600 / 391. Serbest meslek makbuzunda alıcı (şirket) %20 stopajı keser (193).</summary>
    private static List<Entry> Sale(Document d, PostingConfig config)
    {
        var @base = d.BaseTotal;
        var vat = d.VatTotal;
        var received = Money.R2(@base + vat);
        var entries = new List<Entry>();
        if (d.Type == DocType.Freelance && d.PartyTaxId?.Length == 10)
        {
            var stopaj = Money.R2(@base * Withholding);
            entries.Add(new("193", Debit: stopaj, Note: "Kesilen stopaj %20"));
            received = Money.R2(received - stopaj);
        }
        entries.Insert(0, new(PaymentAccount(d.Payment, config, sale: true), Debit: received));
        entries.Add(new("600", Credit: @base));
        if (vat > 0) entries.Add(new("391", Credit: vat));
        return entries;
    }
}
