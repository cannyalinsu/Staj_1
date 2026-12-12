using System.Globalization;
using System.Text.RegularExpressions;

namespace Mizan.Domain.Books;

/// <summary>Değerlenecek dövizli hesap: hesabın döviz tutarı ve değerleme kuru (VUK 280: Merkez Bankası döviz alış kuru).</summary>
public sealed record FxItem(string Account, string Currency, decimal Amount, decimal Rate);

/// <summary>
/// Dönem sonu kur değerlemesi: dövizli varlık ve borç hesapları (1-4 grubu) değerleme kuruyla TL'ye çevrilir, defter bakiyesiyle
/// farkı kambiyo kârı (646) ya da zararı (656) olarak fişe yazılır. Varlıkta (1, 2) değer borç bakiyesi, borçta (3, 4)
/// alacak bakiyesidir. Sonuç sıradan elle fiştir: müşavir kaydetmeden önce düzeltebilir, sonra silebilir.
/// </summary>
public static partial class Revaluation
{
    public const int ItemsMax = 50;

    /// <summary>Kurda en büyük değer ve ondalık (TCMB kurları 4 hane; çapraz kurda 6 hane yeter).</summary>
    public const decimal RateMax = 1_000_000m;
    public const int RateDecimals = 6;

    public const string GainAccount = "646";
    public const string LossAccount = "656";

    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

    /// <param name="balances">Hesabın değerleme günündeki defter bakiyesi (borç artı, alacak eksi).</param>
    /// <exception cref="DomainException">Satır geçersiz ya da fark yok.</exception>
    public static IReadOnlyList<ManualLine> Lines(IReadOnlyList<FxItem> items, IReadOnlyDictionary<string, decimal> balances)
    {
        ArgumentNullException.ThrowIfNull(items);
        ArgumentNullException.ThrowIfNull(balances);
        if (items.Count == 0) throw new DomainException("Değerlenecek en az bir hesap girin.");
        if (items.Count > ItemsMax) throw new DomainException($"Bir seferde en çok {ItemsMax} hesap değerlenir.");
        var seen = new HashSet<string>(StringComparer.Ordinal);
        var lines = new List<ManualLine>();
        for (var i = 0; i < items.Count; i++)
        {
            var row = i + 1;
            var item = items[i];
            var account = item.Account?.Trim() ?? "";
            if (!ManualEntry.IsAccountCode(account) || account[0] is not ('1' or '2' or '3' or '4'))
                throw new DomainException($"{row}. satır: hesap bir varlık ya da borç hesabı olmalı (1-4 grubu, ör. 102.02, 320.05).");
            if (!seen.Add(account)) throw new DomainException($"{row}. satır: {account} iki kez yazılmış.");
            var currency = (item.Currency ?? "").Trim().ToUpperInvariant();
            if (!CurrencyCode().IsMatch(currency)) throw new DomainException($"{row}. satır: döviz kodu üç harf olmalı (ör. USD, EUR).");
            if (currency == "TRY") throw new DomainException($"{row}. satır: TL hesabı değerlenmez.");
            if (item.Amount <= 0 || item.Amount > ManualEntry.AmountMax || item.Amount != Money.R2(item.Amount))
                throw new DomainException($"{row}. satır: döviz tutarı sıfırdan büyük, en çok iki ondalık olmalı.");
            if (item.Rate <= 0 || item.Rate > RateMax || item.Rate != Math.Round(item.Rate, RateDecimals))
                throw new DomainException($"{row}. satır: kur sıfırdan büyük, en çok {RateDecimals} ondalık olmalı.");

            var value = Money.R2(item.Amount * item.Rate);
            if (value > ManualEntry.AmountMax) throw new DomainException($"{row}. satır: değerlenmiş tutar çok büyük.");
            var target = account[0] is '1' or '2' ? value : -value;
            var difference = Money.R2(target - balances.GetValueOrDefault(account));
            if (difference == 0) continue;
            if (Math.Abs(difference) > ManualEntry.AmountMax) throw new DomainException($"{row}. satır: kur farkı çok büyük.");

            var note = $"{currency} {item.Amount.ToString("N2", Tr)} × {item.Rate.ToString("0.######", Tr)}";
            if (difference > 0)
            {
                lines.Add(new ManualLine(account, difference, 0, note));
                lines.Add(new ManualLine(GainAccount, 0, difference, $"{account} kur farkı"));
            }
            else
            {
                lines.Add(new ManualLine(LossAccount, -difference, 0, $"{account} kur farkı"));
                lines.Add(new ManualLine(account, 0, -difference, note));
            }
        }
        if (lines.Count == 0) throw new DomainException("Kur farkı yok: defter bakiyeleri değerlenmiş tutarlara eşit.");
        return lines;
    }

    [GeneratedRegex("^[A-Z]{3}$")]
    private static partial Regex CurrencyCode();
}
