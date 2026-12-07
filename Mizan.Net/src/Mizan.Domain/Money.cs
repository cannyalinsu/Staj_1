using System.Globalization;

namespace Mizan.Domain;

public static class Money
{
    /// <summary>Türkçe tutar biçimi açıkça tanımlı: makine kültürü ne olursa olsun 1.234,56.</summary>
    private static readonly NumberFormatInfo TrNumbers = new()
    {
        NumberDecimalSeparator = ",",
        NumberGroupSeparator = ".",
        NumberGroupSizes = [3],
        NegativeSign = "-",
    };

    /// <summary>Kuruşa yuvarlar; yarım kuruş yukarı (sıfırdan uzağa), Flutter sürümüyle aynı.</summary>
    public static decimal R2(decimal value) => Math.Round(value, 2, MidpointRounding.AwayFromZero);

    /// <summary>İki tutar kuruş toleransıyla eşit mi (fişte yuvarlama farkı).</summary>
    public static bool Near(decimal a, decimal b, decimal tolerance = 0.05m) => Math.Abs(a - b) <= tolerance;

    /// <summary><c>₺1.234,56</c></summary>
    public static string Tl(decimal value, bool symbol = true)
    {
        var text = R2(Math.Abs(value)).ToString("N2", TrNumbers);
        return (value < 0 ? "-" : "") + (symbol ? "₺" : "") + text;
    }
}
