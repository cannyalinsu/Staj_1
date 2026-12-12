using System.Globalization;
using System.Text.RegularExpressions;
using Mizan.Domain.Books;
using Mizan.Web.Documents;

namespace Mizan.Web.Books;

/// <summary>
/// Kur değerlemesi formu: tarih ve dövizli hesap satırları. Tutar Türkçe biçimde ("10.000,00"), kur virgülle en çok
/// altı ondalık ("35,1234"). Boş satırlar atlanır; kural denetimi <see cref="Revaluation"/>'da.
/// </summary>
public sealed partial class FxForm
{
    public const int VisibleRows = 5;

    /// <summary>yyyy-MM-dd.</summary>
    public string? Date { get; set; }
    public List<Row> Rows { get; set; } = [];

    public sealed class Row
    {
        public string? Account { get; set; }
        public string? Currency { get; set; }
        public string? Amount { get; set; }
        public string? Rate { get; set; }
    }

    public static FxForm New(DateOnly date) => new() { Date = date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) };

    public void Pad()
    {
        Rows = [.. Rows.Take(Revaluation.ItemsMax)];
        while (Rows.Count < VisibleRows) Rows.Add(new Row());
    }

    /// <summary>Servis girdisine çevirir; biçim hataları <paramref name="errors"/>'a yazılır, varsa null.</summary>
    public (DateOnly Date, IReadOnlyList<FxItem> Items)? ToInput(List<string> errors)
    {
        ArgumentNullException.ThrowIfNull(errors);
        if (!DateOnly.TryParseExact((Date ?? "").Trim(), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var date))
            errors.Add("Değerleme tarihi geçersiz.");
        var items = new List<FxItem>();
        for (var i = 0; i < Rows.Count && i <= Revaluation.ItemsMax; i++)
        {
            var r = Rows[i];
            if (string.IsNullOrWhiteSpace(r.Account) && string.IsNullOrWhiteSpace(r.Currency) && string.IsNullOrWhiteSpace(r.Amount)
                && string.IsNullOrWhiteSpace(r.Rate)) continue;
            if (!MemberDocumentForm.TryParseAmount(r.Amount, out var amount) || amount is not { } a || a > ManualEntry.AmountMax)
            {
                errors.Add($"{i + 1}. satır: döviz tutarı geçersiz (ör. 10.000,00).");
                continue;
            }
            if (!TryParseRate(r.Rate, out var rate))
            {
                errors.Add($"{i + 1}. satır: kur geçersiz (ör. 35,1234).");
                continue;
            }
            items.Add(new FxItem(r.Account ?? "", r.Currency ?? "", a, rate));
        }
        if (errors.Count == 0 && items.Count == 0) errors.Add("Değerlenecek en az bir hesap girin.");
        return errors.Count > 0 ? null : (date, items);
    }

    /// <summary>Kur: virgülle en çok altı ondalık, binlik ayırıcısız (35,1234).</summary>
    public static bool TryParseRate(string? text, out decimal rate)
    {
        rate = 0;
        var t = (text ?? "").Trim();
        if (!RatePattern().IsMatch(t)) return false;
        return decimal.TryParse(t.Replace(',', '.'), NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out rate);
    }

    /// <summary>İsteğe bağlı tutar (yıl sonu stoku, vergi): boş null, geçersiz false.</summary>
    public static bool TryParseOptional(string? text, out decimal? value) =>
        MemberDocumentForm.TryParseAmount(text, out value) && (value is not { } v || v <= ManualEntry.AmountMax);

    [GeneratedRegex(@"^\d{1,7}(,\d{1,6})?$")]
    private static partial Regex RatePattern();
}
