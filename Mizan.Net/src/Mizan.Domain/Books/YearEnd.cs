namespace Mizan.Domain.Books;

/// <summary>Yıl sonu girdileri: yıl sonu ticari mal stoku (sayım; verilmezse satılan malın maliyeti kaydı yok) ve vergi karşılığı.</summary>
public sealed record YearEndOptions(decimal? EndingStock = null, decimal Tax = 0);

/// <summary>Yıl sonunun ürettiği bir fiş.</summary>
public sealed record YearEndEntry(ManualKind Kind, DateOnly Date, string Description, IReadOnlyList<ManualLine> Lines)
{
    public decimal Total => Money.R2(Lines.Sum(l => l.Debit));
}

/// <summary>Yıl sonu fişleri ve dönem sonucu (kâr artı, zarar eksi): vergi öncesi, vergi karşılığı, net.</summary>
public sealed record YearEndPlan(int Year, IReadOnlyList<YearEndEntry> Entries, decimal PreTax, decimal Tax, decimal Net);

/// <summary>
/// Bilanço esasında yıl sonu (Tekdüzen Hesap Planı, 7/A). Girdi: yılın son gününe kadar bütün kayıtların mizanı (önceki
/// yıllar kapatılmışsa açılış fişiyle başlar). Sırayla:
/// 1) satılan ticari mal maliyeti (stok verildiyse: 621 / 153) ve 7xx gider hesaplarının yansıtma hesabı üzerinden
///    gelir tablosuna aktarılması (770 → 771 → 632 gibi);
/// 2) gelir tablosu hesaplarının (6, 7, 8, 9) 690'a kapanışı;
/// 3) vergi karşılığı (691 / 370), 690 ve 691'in 692'ye, 692'nin 590 (kâr) ya da 591'e (zarar) devri;
/// 4) kapanış fişi (31.12: bakiyeli bütün hesaplar sıfırlanır) ve 5) ertesi yılın açılış fişi (kapanışın tersi).
/// 590/591'in geçmiş yıl kâr/zararına (570/580) aktarılması ve kâr dağıtımı genel kurul kararıyla elle fişle yapılır.
/// </summary>
public static class YearEnd
{
    /// <summary>7/A gider hesabı grubu (ilk iki hane) → yansıtma hesabı ve aktarıldığı hesap.</summary>
    public static readonly IReadOnlyDictionary<string, (string Reflect, string Target)> Reflections =
        new SortedDictionary<string, (string, string)>(StringComparer.Ordinal)
        {
            ["71"] = ("711", "151"),   // direkt ilk madde ve malzeme → yarı mamuller
            ["72"] = ("721", "151"),   // direkt işçilik
            ["73"] = ("731", "151"),   // genel üretim
            ["74"] = ("741", "622"),   // hizmet üretim maliyeti → satılan hizmet maliyeti
            ["75"] = ("751", "630"),   // araştırma geliştirme
            ["76"] = ("761", "631"),   // pazarlama satış dağıtım
            ["77"] = ("771", "632"),   // genel yönetim
            ["78"] = ("781", "660"),   // finansman → kısa vadeli borçlanma giderleri
        };

    public static DateOnly ClosingDate(int year) => new(year, 12, 31);

    public static DateOnly OpeningDate(int year) => new(year + 1, 1, 1);

    /// <summary>Ana hesap kodu (<c>320.01.005</c> → <c>320</c>).</summary>
    public static string Main(string account)
    {
        ArgumentNullException.ThrowIfNull(account);
        var dot = account.IndexOf('.', StringComparison.Ordinal);
        return dot > 0 ? account[..dot] : account;
    }

    /// <summary>Bakiyesi sıfır olmayan hesaplar (kapanıştan sonra boş olmalı; değilse kapanıştan sonra kayıt değişmiş).</summary>
    public static IReadOnlyList<TrialRow> Open(IEnumerable<TrialRow> rows)
    {
        ArgumentNullException.ThrowIfNull(rows);
        return [.. rows.Where(r => r.Balance != 0)];
    }

    /// <exception cref="DomainException">Girdi geçersiz ya da kapatılacak bakiye yok.</exception>
    public static YearEndPlan Plan(int year, IEnumerable<TrialRow> rows, YearEndOptions? options = null)
    {
        ArgumentNullException.ThrowIfNull(rows);
        options ??= new YearEndOptions();
        if (year < 2000 || year > 2099) throw new DomainException("Yıl geçersiz.");
        var tax = Amount(options.Tax, "Vergi karşılığı");
        var stock = options.EndingStock is { } s ? Amount(s, "Yıl sonu stoku") : (decimal?)null;

        var balances = new SortedDictionary<string, decimal>(StringComparer.Ordinal);
        foreach (var r in rows) balances[r.Account] = Money.R2(balances.GetValueOrDefault(r.Account) + r.Balance);

        var closing = ClosingDate(year);
        var entries = new List<YearEndEntry>();
        void Emit(ManualKind kind, DateOnly date, string description, List<ManualLine> lines)
        {
            if (lines.Count > 0) entries.Add(new YearEndEntry(kind, date, description, lines));
        }

        // 1) Satılan ticari mal maliyeti ve yansıtma.
        var reflect = new List<ManualLine>();
        if (stock is { } st)
        {
            if (balances.Any(b => b.Key.StartsWith("153.", StringComparison.Ordinal) && b.Value != 0))
                throw new DomainException("153 alt hesaplı; satılan malın maliyetini elle fişle girin ve stoku boş bırakın.");
            var smm = Money.R2(balances.GetValueOrDefault("153") - st);
            if (smm < 0)
                throw new DomainException($"Yıl sonu stoku defterdeki 153 bakiyesinden ({Money.Tl(balances.GetValueOrDefault("153"))}) büyük olamaz.");
            Add(reflect, balances, "621", smm, "Satılan ticari mallar maliyeti");
            Add(reflect, balances, "153", -smm, $"Yıl sonu stoku {Money.Tl(st)}");
        }
        foreach (var (group, (reflectAccount, target)) in Reflections)
        {
            var accounts = balances.Where(b => b.Value != 0 && Main(b.Key).StartsWith(group, StringComparison.Ordinal)).ToList();
            if (accounts.Count == 0) continue;
            var expenses = accounts.Where(a => Main(a.Key) != reflectAccount).ToList();
            var direct = accounts.Where(a => Main(a.Key) == reflectAccount).ToList();
            var total = Money.R2(expenses.Sum(a => a.Value));
            Add(reflect, balances, target, Money.R2(total + direct.Sum(a => a.Value)), $"{reflectAccount} yansıtma");
            Add(reflect, balances, reflectAccount, -total, $"{target} hesabına");
            Add(reflect, balances, reflectAccount, total, "Gider hesaplarından");
            foreach (var (account, balance) in expenses) Add(reflect, balances, account, -balance, $"{reflectAccount} hesabına");
            foreach (var (account, balance) in direct) Add(reflect, balances, account, -balance, $"{target} hesabına");
        }
        Emit(ManualKind.YearEnd, closing, stock is null ? $"{year} yansıtma kayıtları" : $"{year} satılan malın maliyeti ve yansıtma kayıtları", reflect);

        // 2) Gelir tablosu hesapları 690'a.
        var income = balances.Where(b => b.Value != 0 && Main(b.Key)[0] is '6' or '7' or '8' or '9' && Main(b.Key) is not ("690" or "691" or "692"))
            .ToList();
        var toResult = new List<ManualLine>();
        var revenues = income.Where(b => b.Value < 0).ToList();
        var expensesAll = income.Where(b => b.Value > 0).ToList();
        foreach (var (account, balance) in revenues) Add(toResult, balances, account, -balance, "690 hesabına");
        Add(toResult, balances, "690", Money.R2(revenues.Sum(b => b.Value)), "Gelir hesaplarından");
        Add(toResult, balances, "690", Money.R2(expensesAll.Sum(b => b.Value)), "Gider hesaplarından");
        foreach (var (account, balance) in expensesAll) Add(toResult, balances, account, -balance, "690 hesabına");
        Emit(ManualKind.YearEnd, closing, $"{year} gelir tablosu hesaplarının kapanışı", toResult);

        // 3) Vergi karşılığı ve dönem sonucunun devri.
        var preTax = -balances.GetValueOrDefault("690");
        var transfer = new List<ManualLine>();
        Add(transfer, balances, "691", tax, "Dönem kârı vergi karşılığı");
        Add(transfer, balances, "370", -tax, $"{year} vergi karşılığı");
        var b690 = balances.GetValueOrDefault("690");
        var b691 = balances.GetValueOrDefault("691");
        Add(transfer, balances, "690", -b690, "692 hesabına");
        Add(transfer, balances, "691", -b691, "692 hesabına");
        Add(transfer, balances, "692", Money.R2(b690 + b691), "Dönem kârı/zararı ve vergi karşılığı");
        var b692 = balances.GetValueOrDefault("692");
        var net = -b692;
        Add(transfer, balances, "692", -b692, net >= 0 ? "590 hesabına" : "591 hesabına");
        Add(transfer, balances, net >= 0 ? "590" : "591", b692, net >= 0 ? $"{year} dönem net kârı" : $"{year} dönem net zararı");
        Emit(ManualKind.YearEnd, closing, $"{year} dönem sonucunun devri", transfer);

        // 4) Kapanış ve 5) açılış: önce alacak bakiyeliler borçlandırılır, sonra borç bakiyeliler alacaklandırılır.
        var remaining = balances.Where(b => b.Value != 0).OrderBy(b => b.Value > 0).ThenBy(b => b.Key, StringComparer.Ordinal).ToList();
        var close = new List<ManualLine>();
        var open = new List<ManualLine>();
        foreach (var (account, balance) in remaining) Add(close, balances, account, -balance, "");
        foreach (var (account, balance) in remaining.OrderBy(b => b.Value < 0).ThenBy(b => b.Key, StringComparer.Ordinal))
            Add(open, null, account, balance, "");
        Emit(ManualKind.Closing, closing, $"{year} kapanış fişi", close);
        Emit(ManualKind.Opening, OpeningDate(year), $"{year + 1} açılış fişi", open);

        if (entries.Count == 0) throw new DomainException($"{year} yılında kapatılacak bakiye yok.");
        return new YearEndPlan(year, entries, Money.R2(preTax), tax, Money.R2(net));
    }

    /// <summary>İşaretli tutarı satıra çevirir (artı borç, eksi alacak) ve bakiyeyi günceller; sıfır tutar satır açmaz.</summary>
    private static void Add(List<ManualLine> lines, SortedDictionary<string, decimal>? balances, string account, decimal signed, string note)
    {
        if (signed == 0) return;
        lines.Add(signed > 0 ? new ManualLine(account, signed, 0, note) : new ManualLine(account, 0, -signed, note));
        if (balances is not null) balances[account] = Money.R2(balances.GetValueOrDefault(account) + signed);
    }

    private static decimal Amount(decimal value, string name)
    {
        if (value < 0) throw new DomainException($"{name} eksi olamaz.");
        if (value > ManualEntry.AmountMax) throw new DomainException($"{name} çok büyük.");
        if (value != Money.R2(value)) throw new DomainException($"{name} en çok iki ondalık (kuruş) olabilir.");
        return value;
    }
}
