using Mizan.Domain.Documents;
using Mizan.Domain.Records;

namespace Mizan.Domain.Books;

/// <summary>Demirbaş amortismanı (Flutter: models/asset.dart schedule, posting.dart depreciationEntries).</summary>
public static class Depreciation
{
    /// <summary>
    /// Kabul edilen en uzun faydalı ömür. Telefon ömrü denetlemez; 0, eksi ya da bundan uzun ömürlü kayıt için
    /// plan çıkmaz (Flutter'da 0 ömür sonsuz orana, çok uzun ömür sınırsız döngüye yol açardı).
    /// </summary>
    public const int MaxLife = 100;

    /// <summary>Normal: 1/ömür; azalan: 2/ömür, en çok %50.</summary>
    public static decimal Rate(this AssetEntry a)
    {
        ArgumentNullException.ThrowIfNull(a);
        if (a.Life is < 1 or > MaxLife) return 0;
        var r = 1m / a.Life;
        return a.Method == DepreciationMethod.Straight ? r : Math.Min(r * 2, 0.5m);
    }

    /// <summary>Yıl yıl ayrılan amortisman. Azalanda son yıl kalan değerin tamamı ayrılır.</summary>
    public static IReadOnlyList<(int Year, decimal Amount)> Schedule(this AssetEntry a)
    {
        ArgumentNullException.ThrowIfNull(a);
        var output = new List<(int, decimal)>();
        if (a.Life is < 1 or > MaxLife) return output;
        var rate = a.Rate();
        var left = a.Cost;
        for (var i = 0; i < a.Life && left > 0.004m; i++)
        {
            var last = i == a.Life - 1;
            var amount = Money.R2(last ? left : a.Method == DepreciationMethod.Straight ? a.Cost * rate : left * rate);
            output.Add((a.Date.Year + i, amount > left ? Money.R2(left) : amount));
            left = Money.R2(left - amount);
        }
        return output;
    }

    /// <summary>Yıl sonuna kadar birikmiş amortisman.</summary>
    public static decimal Accumulated(this AssetEntry a, int year) =>
        Money.R2(a.Schedule().Where(s => s.Year <= year).Sum(s => s.Amount));

    /// <summary>Yıl için amortisman kaydı (770 / 257).</summary>
    public static IReadOnlyList<Entry> Entries(AssetEntry a, int year)
    {
        ArgumentNullException.ThrowIfNull(a);
        var amount = a.Schedule().Where(s => s.Year == year).Sum(s => s.Amount);
        if (amount <= 0) return [];
        return [new("770", Debit: Money.R2(amount), Note: $"Amortisman {a.Name}"), new("257", Credit: Money.R2(amount), Note: a.Name)];
    }
}
