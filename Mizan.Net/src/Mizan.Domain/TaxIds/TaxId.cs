namespace Mizan.Domain.TaxIds;

/// <summary>Vergi kimlik numarası (VKN, 10 hane) ve T.C. kimlik numarası (TCKN, 11 hane) denetimi.</summary>
public static class TaxId
{
    /// <summary>VKN kontrol hanesi doğru mu.</summary>
    public static bool IsValidVkn(string s)
    {
        if (s.Length != 10 || !s.All(char.IsAsciiDigit))
        {
            return false;
        }

        var sum = 0;
        for (var i = 0; i < 9; i++)
        {
            var t = (s[i] - '0' + 9 - i) % 10;
            var v = t * (1 << (9 - i)) % 9;
            if (t != 0 && v == 0)
            {
                v = 9;
            }

            sum += v;
        }

        return (10 - (sum % 10)) % 10 == s[9] - '0';
    }

    /// <summary>TCKN 10. ve 11. haneleri doğru mu; ilk hane sıfır olamaz.</summary>
    public static bool IsValidTckn(string s)
    {
        if (s.Length != 11 || !s.All(char.IsAsciiDigit) || s[0] == '0')
        {
            return false;
        }

        var d = s.Select(c => c - '0').ToArray();
        var odd = d[0] + d[2] + d[4] + d[6] + d[8];
        var even = d[1] + d[3] + d[5] + d[7];
        if ((((odd * 7) - even) % 10 + 10) % 10 != d[9])
        {
            return false;
        }

        return d.Take(10).Sum() % 10 == d[10];
    }

    /// <summary>Nihai tüketici yer tutucuları (1111111111 / 11111111111).</summary>
    public static bool IsPlaceholder(string s) => s is "1111111111" or "11111111111";

    public static bool IsValid(string s) =>
        IsPlaceholder(s) || (s.Length == 10 ? IsValidVkn(s) : IsValidTckn(s));
}
