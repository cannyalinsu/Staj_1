using System.Globalization;
using Mizan.Domain.Companies;
using TaxIdRules = Mizan.Domain.TaxIds.TaxId;

namespace Mizan.Domain.Documents;

public enum Level
{
    Error,
    Warning,
    Info,
}

public sealed record Issue(Level Level, string Text);

/// <summary>Belge denetimleri (Flutter: lib/domain/checks.dart; aynı girdi aynı sonucu vermeli).</summary>
public static class DocumentChecks
{
    /// <summary>Mükerrer anahtarı: ETTN ya da VKN + no + tarih (+ Z no).</summary>
    public static string? DupKey(Document d)
    {
        ArgumentNullException.ThrowIfNull(d);
        if (!string.IsNullOrEmpty(d.Ettn)) return "e:" + d.Ettn.ToLowerInvariant();
        if (d.PartyTaxId is null || d.Number is null || d.Date is not { } date) return null;
        return string.Create(CultureInfo.InvariantCulture,
            $"n:{d.PartyTaxId}:{d.Number}:{date.Year}-{date.Month}-{date.Day}:{d.ZNo ?? ""}");
    }

    /// <summary>Belgeyi kurallara göre denetler; en ağır sorun önce gelir.</summary>
    public static IReadOnlyList<Issue> Check(Document d, Company company, IEnumerable<Document> others, DateOnly today)
    {
        ArgumentNullException.ThrowIfNull(d);
        ArgumentNullException.ThrowIfNull(company);
        ArgumentNullException.ThrowIfNull(others);
        var rules = TaxRules.ForYear(d.Day.Year);
        var issues = new List<Issue>();

        if (d.Total is null) issues.Add(new(Level.Error, "Toplam okunamadı"));
        if (d.Date is null) issues.Add(new(Level.Error, "Tarih yok"));
        else if (d.Date > today.AddDays(1)) issues.Add(new(Level.Error, "Tarih ileri bir gün"));

        var party = d.PartyTaxId;
        var who = d.IsSale ? "Müşteri" : "Satıcı";
        if (string.IsNullOrEmpty(party))
        {
            if (!d.IsSale) issues.Add(new(Level.Warning, $"{who} vergi no yok"));
        }
        else if (TaxIdRules.IsPlaceholder(party)) issues.Add(new(Level.Info, $"{who} vergi no genel"));
        else if (!TaxIdRules.IsValid(party)) issues.Add(new(Level.Error, "Vergi no geçersiz"));

        var buyer = d.BuyerTaxId;
        if (!d.IsSale && !string.IsNullOrEmpty(buyer) && !TaxIdRules.IsPlaceholder(buyer) && buyer != company.TaxId)
            issues.Add(new(Level.Error, "Alıcı başka firma"));

        if (d.Lines.Count == 0) issues.Add(new(Level.Warning, "KDV ayrımı yok"));
        else if (d.Total is { } total && d.Type != DocType.Freelance
                 && !Money.Near(Money.R2(d.Lines.Sum(l => l.Gross)), total))
            issues.Add(new(Level.Error, "Toplam tutmuyor"));

        foreach (var line in d.Lines.Where(l => !rules.VatRates.Contains(l.Rate)))
            issues.Add(new(Level.Warning, string.Create(CultureInfo.InvariantCulture, $"Eski ya da geçersiz oran %{line.Rate}")));

        if (!d.IsSale && d.Type == DocType.Receipt && d.Total > rules.InvoiceLimit)
            issues.Add(new(Level.Warning, $"{Money.Tl(rules.InvoiceLimit).Replace(",00", "", StringComparison.Ordinal)} üstü fatura olmalı"));

        if (DupKey(d) is { } key && others.Any(o => o.Id != d.Id && DupKey(o) == key))
            issues.Add(new(Level.Error, "Mükerrer olabilir"));

        if (!d.IsSale && d.Category.IsCarExpense() && company.HasCar)
            issues.Add(new(Level.Warning, $"Binek araç · %{Percent(rules.CarExpenseRatio)} gider"));
        if (d.Type == DocType.Freelance && !d.IsSale) issues.Add(new(Level.Info, "Stopaj %20"));
        if (!d.IsSale && d.Category == Category.Fixture && d.BaseTotal <= rules.FixtureLimit)
            issues.Add(new(Level.Info, "Doğrudan gider yazılabilir"));

        // Sıralama kararlı: aynı seviyedekiler eklenme sırasını korur (Dart'taki sort ile aynı sonuç).
        return [.. issues.OrderBy(i => i.Level)];
    }

    /// <summary>Hata ya da uyarı yoksa belge toplu onaya hazırdır.</summary>
    public static bool IsReady(IReadOnlyList<Issue> issues) => issues.All(i => i.Level == Level.Info);

    /// <summary>Listede gösterilecek tek satırlık neden.</summary>
    public static Issue Headline(Document d, IReadOnlyList<Issue> issues)
    {
        ArgumentNullException.ThrowIfNull(d);
        ArgumentNullException.ThrowIfNull(issues);
        if (issues.Count > 0) return issues[0];
        if (d.Lines.Count > 1) return new(Level.Info, $"{Count(d.Lines.Count)} KDV oranı ayrıldı");
        return new(Level.Info, d.Source.Label());
    }

    internal static int Percent(decimal ratio) => (int)Math.Round(ratio * 100, MidpointRounding.AwayFromZero);

    private static string Count(int n) => n switch
    {
        2 => "İki",
        3 => "Üç",
        4 => "Dört",
        _ => n.ToString(CultureInfo.InvariantCulture),
    };
}
