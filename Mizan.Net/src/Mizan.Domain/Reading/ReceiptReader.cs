using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using Mizan.Domain.Documents;
using TaxIdRules = Mizan.Domain.TaxIds.TaxId;

namespace Mizan.Domain.Reading;

/// <summary>
/// Yazar kasa fişinin OCR metni. Flutter: lib/domain/receipt_parser.dart; aynı girdi aynı sonucu vermeli
/// (tutarlar burada <c>decimal</c>, belgeye sığmayacak kadar büyük tutar okunmamış sayılır).
/// </summary>
public static partial class ReceiptReader
{
    /// <summary>Okunacak en uzun metin; bir fişin OCR'ı birkaç KB'tır.</summary>
    public const int MaxLength = 50_000;

    /// <summary>Fişte görülebilen KDV oranları (8 ve 18 eski fişler için).</summary>
    private static readonly int[] Rates = [1, 8, 10, 18, 20];

    private static readonly string[] Months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"];

    private static readonly string[] SkipName = ["TARIH", "SAAT", "FIS", "V.D", "VD.", "VKN", "TEL", "CAD", "SOK", "MAH", "NO:"];

    private static readonly (Category Category, string[] Words)[] Keywords =
    [
        (Category.Fuel, ["PETROL", "AKARYAKIT", "BENZIN", "MOTORIN", "DIZEL", "LPG"]),
        (Category.Transport, ["OTOPARK", "TAKSI", "OTOYOL", "KOPRU"]),
        (Category.Food, ["RESTORAN", "LOKANTA", "CAFE", "KAFE", "KEBAP", "PIDE", "SIMIT", "FIRIN", "PASTANE"]),
        (Category.Market, ["MARKET", "GIDA", "BAKKAL", "MANAV"]),
        (Category.Office, ["KIRTASIYE", "KITABEVI", "OFIS", "BILGISAYAR"]),
        (Category.Cargo, ["KARGO", "KURYE"]),
    ];

    /// <summary>Fişin OCR metni; okunacak bir şey yoksa ya da metin işlemciyi tutarsa null.</summary>
    public static ReadResult? Parse(string? text, int? maxYear = null)
    {
        if (string.IsNullOrWhiteSpace(text)) return null;
        if (text.Length > MaxLength) text = text[..MaxLength];
        try
        {
            return ParseText(text, maxYear ?? DateTime.Now.Year + 1);
        }
        catch (RegexMatchTimeoutException)
        {
            return null;
        }
    }

    /// <summary>Eşleştirme için Türkçe harfleri sadeleştirip büyütür.</summary>
    public static string Fold(string s)
    {
        ArgumentNullException.ThrowIfNull(s);
        var b = new StringBuilder(s.Length);
        foreach (var c in s)
        {
            b.Append(c switch
            {
                'İ' => 'I',
                'ı' => 'i',
                'Ş' => 'S',
                'ş' => 's',
                'Ğ' => 'G',
                'ğ' => 'g',
                'Ü' => 'U',
                'ü' => 'u',
                'Ö' => 'O',
                'ö' => 'o',
                'Ç' => 'C',
                'ç' => 'c',
                _ => c,
            });
        }
        // Türkçe harfler çıktıktan sonra kültürsüz büyütme (Dart toUpperCase ile aynı: i → I).
        return b.ToString().ToUpperInvariant();
    }

    /// <summary>
    /// Türkçe tutar biçimleri: <c>1.234,56</c>, <c>*1.234,56</c>, <c>₺1.234,56</c>, karekodda <c>1234.56</c>.
    /// Belgeye sığmayan tutar null.
    /// </summary>
    public static decimal? ParseAmount(string raw)
    {
        ArgumentNullException.ThrowIfNull(raw);
        var s = AmountNoise().Replace(raw, "");
        if (s.EndsWith("TL", StringComparison.OrdinalIgnoreCase)) s = s[..^2];
        // OCR'ın rakam yerine okuduğu harfler.
        s = s.Replace('O', '0').Replace('o', '0').Replace('I', '1').Replace('l', '1').Replace('|', '1');
        if (s.Length == 0) return null;
        if (s.Contains(',', StringComparison.Ordinal)) s = s.Replace(".", "", StringComparison.Ordinal).Replace(',', '.');
        else if (!DotDecimal().IsMatch(s)) s = s.Replace(".", "", StringComparison.Ordinal);
        return decimal.TryParse(s, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out var d) && d <= Document.MaxAmount ? d : null;
    }

    private static ReadResult ParseText(string text, int maxYear)
    {
        var rawLines = text.Split('\n').Select(l => l.Trim()).Where(l => l.Length > 0).ToList();
        var lines = rawLines.Select(l => FixDigits(Fold(l))).ToList();
        var all = string.Join('\n', lines);
        var uncertain = new HashSet<string>(StringComparer.Ordinal);

        // Satıcı: üstteki ilk anlamlı satır.
        string? seller = null;
        for (var i = 0; i < rawLines.Count && i < 4; i++)
        {
            var l = lines[i];
            if (Letters3().IsMatch(l) && !SkipName.Any(w => l.Contains(w, StringComparison.Ordinal)))
            {
                seller = rawLines[i];
                break;
            }
        }
        uncertain.Add("seller"); // ünvanı her zaman kullanıcı görsün

        // VKN/TCKN: önce geçerli olanı al.
        var taxId = TaxIdNumber().Matches(all).Select(m => m.Groups[1].Value).FirstOrDefault(TaxIdRules.IsValid);
        if (taxId is null)
        {
            // Kontrol hanesi tutmasa da "V.D." yanındaki numarayı göster; kullanıcı düzeltsin.
            taxId = TaxOffice().Match(all) is { Success: true } vd ? vd.Groups[1].Value : null;
            uncertain.Add("taxId");
        }

        var found = FindDate(all, maxYear);
        var date = found?.Date;
        if (found is null || found.Value.Guessed) uncertain.Add("date");
        // Okuma kötüyse (onarım ya da tahmin gerektiyse) geçerli görünen tarih de yanlış olabilir (2018 → 2013).
        var poor = rawLines.Any(l => HasColonAmount(Fold(l)));

        var number = FisNo().Match(all) is { Success: true } fn ? fn.Groups[1].Value : null;
        if (number is null) uncertain.Add("number");
        var zNo = ZNo().Match(all) is { Success: true } zn ? zn.Groups[1].Value : null;

        decimal? total = null, topKdv = null;
        var byRate = new Dictionary<int, decimal>();
        foreach (var l in lines)
        {
            var compact = l.Replace(" ", "", StringComparison.Ordinal);
            if (compact.StartsWith("TOPKDV", StringComparison.Ordinal) || compact.StartsWith("TOPLAMKDV", StringComparison.Ordinal))
            {
                topKdv = LastAmount(l);
            }
            else if (KdvOnly().IsMatch(l))
            {
                topKdv = LastAmount(l) ?? topKdv; // "KDV *0,61" (OCR V'yi U/Ų da okur)
            }
            else if ((TotalLabel().IsMatch(l) && !NotTotal().IsMatch(l)) || TopOnly().IsMatch(l))
            {
                total = LastAmount(l) ?? total;
            }
            else if (!compact.StartsWith("ARATOPLAM", StringComparison.Ordinal) && !compact.StartsWith("KDV", StringComparison.Ordinal))
            {
                foreach (Match m in RateItem().Matches(l))
                {
                    var rate = int.Parse(m.Groups[1].Value, CultureInfo.InvariantCulture);
                    if (ParseAmount(m.Groups[2].Value) is { } v) byRate[rate] = byRate.GetValueOrDefault(rate) + v;
                }
            }
        }

        var vatLines = byRate.Select(e => VatLine.FromGross(e.Key, Money.R2(e.Value))).OrderBy(l => l.Rate).ToList();

        // Tek oranlı fişte satır tutarı ile KDV tutmuyorsa çizgili sıfır (8/9 → 0) adaylarını dene; KDV'yle tam tutan tek aday alınır.
        if (vatLines.Count == 1 && topKdv is { } kdv1 && !Money.Near(vatLines[0].Vat, kdv1, 0.02m))
        {
            var rate = vatLines[0].Rate;
            var hits = new HashSet<(decimal, decimal)>();
            foreach (var g in ZeroVariants(Fixed(vatLines[0].Gross)))
                foreach (var v in ZeroVariants(Fixed(kdv1)))
                    if (Cents(Dec(g.Value) * rate / (100 + rate)) == Cents(Dec(v.Value))) hits.Add((Dec(g.Value), Dec(v.Value)));
            if (hits.Count == 1)
            {
                var (g, v) = hits.Single();
                vatLines = [VatLine.FromGross(rate, g)];
                topKdv = v;
                if (total is { } t && ZeroVariants(Fixed(t)).Any(x => Dec(x.Value) == g)) total = g;
                uncertain.Add("total");
                poor = true;
            }
        }

        // Kalem yok, toplam ile KDV hiçbir oranla tutmuyor (ör. KDV toplamdan büyük): aynı onarım, oran da aranır.
        if (vatLines.Count == 0 && total is { } t2 && topKdv is { } kdv2 && !Rates.Any(r => Math.Abs(Cents(t2 * r / (100 + r)) - Cents(kdv2)) <= 1))
        {
            var hits = new HashSet<(decimal, decimal, int)>();
            foreach (var g in ZeroVariants(Fixed(t2)))
                foreach (var v in ZeroVariants(Fixed(kdv2)))
                    foreach (var r in Rates)
                        if (Cents(Dec(g.Value) * r / (100 + r)) == Cents(Dec(v.Value)) && Dec(v.Value) > 0) hits.Add((Dec(g.Value), Dec(v.Value), r));
            if (hits.Count == 1)
            {
                var (g, v, r) = hits.Single();
                total = g;
                topKdv = v;
                vatLines = [VatLine.FromGross(r, g)];
            }
            uncertain.Add("total");
            poor = true;
        }

        // Toplam etiketi okunamadıysa ödeme satırındaki tutar (nakitte para üstü varsa alınmaz).
        if (total is null && vatLines.Count == 0)
        {
            foreach (var l in lines)
            {
                var cash = l.Contains("NAKIT", StringComparison.Ordinal);
                if (!(CardWord().IsMatch(l) || cash) || (cash && Change().IsMatch(all))) continue;
                if (LastAmount(l) is { } a)
                {
                    total = a;
                    uncertain.Add("total");
                    poor = true;
                    break;
                }
            }
        }

        // Kalem ve KDV etiketi yoksa oranı, KDV tutarından bul (tek oran tutmalı). Aday yalnız tek başına duran
        // (etiketi okunamamış sütun) ya da KDV yazan satırdaki tutar; kalem satırındaki birim fiyat sayılmaz.
        if (vatLines.Count == 0 && total is { } t3 && topKdv is null)
        {
            var amounts = new HashSet<long>();
            foreach (var l in lines.Where(l => AmountOnly().IsMatch(l) || l.Contains("KDV", StringComparison.Ordinal)))
                foreach (Match m in AmountRx().Matches(l))
                    if (ParseAmount(m.Groups[1].Value) is { } a) amounts.Add(Cents(a));
            var fit = Rates.Where(r => Cents(t3 * r / (100 + r)) is var v && v > 0 && amounts.Contains(v)).ToList();
            if (fit.Count == 1)
            {
                vatLines = [VatLine.FromGross(fit[0], t3)];
                uncertain.Add("lines");
                poor = true;
            }
        }

        // Kalem yoksa TOPKDV'den tek oranı tahmin et.
        if (vatLines.Count == 0 && total is { } t4 && topKdv is { } kdv4 && t4 > kdv4)
        {
            var rate = kdv4 / (t4 - kdv4) * 100;
            foreach (var r in Rates)
            {
                if (Math.Abs(rate - r) < 0.6m)
                {
                    vatLines = [new VatLine(r, Money.R2(t4 - kdv4), kdv4)];
                    uncertain.Add("lines");
                }
            }
        }
        if (vatLines.Count == 0) uncertain.Add("lines");

        var sum = Money.R2(vatLines.Sum(l => l.Gross));
        if (total is null)
        {
            if (vatLines.Count > 0) total = sum;
            uncertain.Add("total");
        }
        else if (vatLines.Count > 0 && !Money.Near(sum, total.Value))
        {
            uncertain.Add("total");
        }
        if (topKdv is { } kdv5 && vatLines.Count > 0)
        {
            var vat = Money.R2(vatLines.Sum(l => l.Vat));
            if (!Money.Near(vat, kdv5, 0.05m * vatLines.Count)) uncertain.Add("lines");
        }
        // Toplam kalem satırlarıyla doğrulanamıyorsa metinde ikinci kez (ödeme, kalem) geçmeli; tek yerde geçen tutarı
        // OCR yanlış okumuş olabilir (8.07 → 3.07).
        if (total is { } t5 && !(byRate.Count > 0 && Money.Near(sum, t5)))
        {
            var c = Cents(t5);
            // Tarihin gün.ay kısmı ("03.07.2020" → 3,07) tutar sayılmasın.
            var noDates = ShortDate().Replace(IsoDate().Replace(DayMonthYear().Replace(all, " "), " "), " ");
            var seen = AmountRx().Matches(noDates).Count(m => ParseAmount(m.Groups[1].Value) is { } a && Cents(a) == c);
            if (seen < 2) uncertain.Add("total");
        }
        if (poor) uncertain.Add("date");

        Payment? payment = null;
        if (all.Contains("KREDI", StringComparison.Ordinal) || all.Contains("KART", StringComparison.Ordinal)) payment = Payment.Card;
        else if (all.Contains("NAKIT", StringComparison.Ordinal)) payment = Payment.Cash;

        var head = Fold(seller ?? "") + all;
        Category? category = Keywords.FirstOrDefault(k => k.Words.Any(w => head.Contains(w, StringComparison.Ordinal))) is { Words: not null } hit
            ? hit.Category : null;

        return new ReadResult(DocSource.Ocr)
        {
            Type = DocType.Receipt,
            PartyName = seller,
            PartyTaxId = taxId,
            Number = number,
            ZNo = zNo,
            Date = date,
            Lines = vatLines,
            Total = total,
            Payment = payment,
            Category = category,
            Uncertain = uncertain,
        };
    }

    private static decimal? LastAmount(string line) =>
        AmountRx().Matches(line) is { Count: > 0 } ms ? ParseAmount(ms[^1].Groups[1].Value) : null;

    private static long Cents(decimal v) => (long)Math.Round(v * 100, MidpointRounding.AwayFromZero);

    private static string Fixed(decimal v) => v.ToString("F2", CultureInfo.InvariantCulture);

    private static decimal Dec(string s) => decimal.Parse(s, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture);

    /// <summary>
    /// Çizgili sıfırlı (Ø) yazıcıların sıfırını OCR 8 ya da 9 okur. Bir sayının 8/9 hanelerinden bazıları 0 yapılarak
    /// elde edilen adaylar, değişen hane sayısıyla.
    /// </summary>
    private static IEnumerable<(string Value, int Changed)> ZeroVariants(string s)
    {
        var at = Enumerable.Range(0, s.Length).Where(i => s[i] is '8' or '9').ToArray();
        if (at.Length > 6)
        {
            yield return (s, 0);
            yield break;
        }
        for (var mask = 0; mask < 1 << at.Length; mask++)
        {
            var c = s.ToCharArray();
            var n = 0;
            for (var k = 0; k < at.Length; k++)
            {
                if ((mask & (1 << k)) != 0)
                {
                    c[at[k]] = '0';
                    n++;
                }
            }
            yield return (new string(c), n);
        }
    }

    /// <summary>Geçersiz okunan tarih parçasını onarır: en az hane değiştiren tek geçerli aday.</summary>
    private static (int Value, bool Fixed)? DatePart(string s, Func<int, bool> ok)
    {
        var plain = int.Parse(s, CultureInfo.InvariantCulture);
        if (ok(plain)) return (plain, false);
        var hits = ZeroVariants(s).Where(v => ok(int.Parse(v.Value, CultureInfo.InvariantCulture))).ToList();
        if (hits.Count == 0) return null;
        var best = hits.Min(v => v.Changed);
        var top = hits.Where(v => v.Changed == best).ToList();
        return top.Count == 1 ? (int.Parse(top[0].Value, CultureInfo.InvariantCulture), true) : null;
    }

    /// <summary>
    /// Belge tarihi ve emin olunmadığı. Önce gün.ay.yıl (çizgili sıfır onarımıyla), sonra ISO; en son 2 haneli yıl ve
    /// İngilizce ay adı (bunlar işaretli döner).
    /// </summary>
    private static (DateOnly Date, bool Guessed)? FindDate(string all, int maxYear)
    {
        bool OkYear(int v) => v >= 2000 && v <= maxYear;
        // Takvimde olmayan gün (31.09) geçersizdir; sonraki aya kaydırılmaz.
        DateOnly? Valid(int y, int mo, int d) =>
            OkYear(y) && mo is >= 1 and <= 12 && d >= 1 && d <= DateTime.DaysInMonth(y, mo) ? new DateOnly(y, mo, d) : null;

        foreach (Match m in DayMonthYear().Matches(all))
        {
            var d = DatePart(m.Groups[1].Value, v => v is >= 1 and <= 31);
            var mo = DatePart(m.Groups[2].Value, v => v is >= 1 and <= 12);
            var y = DatePart(m.Groups[3].Value, OkYear);
            if (d is null || mo is null || y is null) continue;
            if (Valid(y.Value.Value, mo.Value.Value, d.Value.Value) is { } t) return (t, d.Value.Fixed || mo.Value.Fixed || y.Value.Fixed);
        }
        foreach (Match m in IsoDate().Matches(all))
        {
            if (Valid(Int(m.Groups[1].Value), Int(m.Groups[2].Value), Int(m.Groups[3].Value)) is { } t) return (t, false);
        }
        foreach (Match m in ShortDate().Matches(all))
        {
            if (Valid(2000 + Int(m.Groups[3].Value), Int(m.Groups[2].Value), Int(m.Groups[1].Value)) is { } t) return (t, true);
        }
        foreach (Match m in MonthDate().Matches(all))
        {
            // "MAY 2024": gün yok, yalnız yıl.
            if (m.Groups[3].Value.Length == 0 && OkYear(Int(m.Groups[2].Value + m.Groups[4].Value))) continue;
            var y = Int(m.Groups[4].Value);
            var month = Array.IndexOf(Months, m.Groups[1].Value[..3]) + 1;
            if (Valid(y < 100 ? 2000 + y : y, month, Int(m.Groups[2].Value)) is { } t) return (t, true);
        }
        return null;
    }

    private static int Int(string s) => int.Parse(s, CultureInfo.InvariantCulture);

    /// <summary>Nokta vuruşlu baskıda virgül ":" okunur ("15:99"); saat olamayan değer tutardır ("14:58" saat kalır).</summary>
    private static string Colon(Match m)
    {
        var h = m.Groups[1].Value;
        var min = Int(m.Groups[2].Value);
        return h.Length == 2 && Int(h) < 24 && min < 60 ? m.Value : $"{h},{m.Groups[2].Value}";
    }

    private static bool ColonOk(string l) => !l.Contains("SAAT", StringComparison.Ordinal) && !DayMonthYear().IsMatch(l);

    /// <summary>Satırda ":" ile okunmuş tutar var mı (nokta vuruşlu, kötü okunmuş baskı işareti).</summary>
    private static bool HasColonAmount(string l) => ColonOk(l) && ColonAmount().Matches(l).Any(m => Colon(m) != m.Value);

    private static string FixDigits(string l)
    {
        var s = ColonOk(l) ? ColonAmount().Replace(l, Colon) : l;
        s = SplitDecimal().Replace(s, m => m.Groups[1].Value + m.Groups[2].Value);
        return OcrAmount().Replace(s, m => m.Value.Any(char.IsAsciiDigit) ? m.Value.Replace('O', '0') : m.Value);
    }

    /// <summary>Bir eşleşmenin en uzun süresi (ms): kötü niyetli metin işlemciyi tutamasın.</summary>
    private const int Timeout = 250;

    // Dart'taki \d yalnız ASCII rakamdır; .NET'te Unicode rakamları da tuttuğu için [0-9] yazılır.
    private const RegexOptions Opt = RegexOptions.CultureInvariant;

    [GeneratedRegex(@"[*₺\s]", Opt, Timeout)]
    private static partial Regex AmountNoise();

    [GeneratedRegex(@"^[0-9]+\.[0-9]{1,2}$", Opt, Timeout)]
    private static partial Regex DotDecimal();

    [GeneratedRegex(@"\*?\s*([0-9]{1,3}(?:[.,][0-9]{3})*[.,][0-9]{2}|[0-9]+[.,][0-9]{2})(?![0-9])", Opt, Timeout)]
    private static partial Regex AmountRx();

    /// <summary>OCR ayırıcıdan sonra boşluk koyabilir ("28.07. 2020").</summary>
    [GeneratedRegex(@"([0-9]{2})[./-] ?([0-9]{2})[./-] ?([0-9]{4})", Opt, Timeout)]
    private static partial Regex DayMonthYear();

    [GeneratedRegex(@"FIS\s*N[O0]\s*[:.]?\s*([0-9]+)", Opt, Timeout)]
    private static partial Regex FisNo();

    [GeneratedRegex(@"Z\s*N[O0]\s*[:.]?\s*([0-9]+)", Opt, Timeout)]
    private static partial Regex ZNo();

    /// <summary>Satırın tamamı "etiket *tutar" (adet, oran gibi başka sayı yok).</summary>
    [GeneratedRegex(@"^KD\S\s*\*?\s*[0-9.,]*[.,][0-9]{2}$", Opt, Timeout)]
    private static partial Regex KdvOnly();

    [GeneratedRegex(@"^TOP\s*\*?\s*[0-9.,]*[.,][0-9]{2}$", Opt, Timeout)]
    private static partial Regex TopOnly();

    [GeneratedRegex(@"^\*?\s*[0-9.,]*[.,][0-9]{2}$", Opt, Timeout)]
    private static partial Regex AmountOnly();

    [GeneratedRegex(@"%\s*([0-9]{1,2})\s*\*?\s*([0-9]{1,3}(?:[.,][0-9]{3})*[.,][0-9]{2}|[0-9]+[.,][0-9]{2})", Opt, Timeout)]
    private static partial Regex RateItem();

    [GeneratedRegex(@"(?<![0-9])([0-9]{10,11})(?![0-9])", Opt, Timeout)]
    private static partial Regex TaxIdNumber();

    [GeneratedRegex(@"(?:V\.?\s?D\.?|VKN|VERGI)[^0-9]{0,20}([0-9]{10,11})(?![0-9])", Opt, Timeout)]
    private static partial Regex TaxOffice();

    /// <summary>Tutar biçimindeki parçalarda OCR'ın 0 yerine okuduğu O harfi ("*32O,00" → "*320,00").</summary>
    [GeneratedRegex(@"(?<![A-Z])[0-9O][0-9O.,]*[.,][0-9O]{2}(?![0-9A-Z])", Opt, Timeout)]
    private static partial Regex OcrAmount();

    /// <summary>OCR bazen ondalık ayırıcıdan sonra boşluk koyar ("*2.169, 15" → "*2.169,15").</summary>
    [GeneratedRegex(@"([0-9][.,])\s+([0-9]{2})(?![0-9])", Opt, Timeout)]
    private static partial Regex SplitDecimal();

    [GeneratedRegex(@"(?<![0-9:])([0-9]{1,3}):([0-9]{2})(?![0-9:])", Opt, Timeout)]
    private static partial Regex ColonAmount();

    [GeneratedRegex(@"(?<![0-9])([0-9]{4})-([0-9]{2})-([0-9]{2})(?![0-9])", Opt, Timeout)]
    private static partial Regex IsoDate();

    [GeneratedRegex(@"(?<![0-9.,/-])([0-9]{2})[./-]([0-9]{2})[./-]([0-9]{2})(?![0-9.,/-])", Opt, Timeout)]
    private static partial Regex ShortDate();

    [GeneratedRegex(@"(?<![A-Z])(JAN(?:UARY)?|FEB(?:RUARY)?|MAR(?:CH)?|APR(?:IL)?|MAY|JUNE?|JULY?|AUG(?:UST)?|SEP(?:T(?:EMBER)?)?|OCT(?:OBER)?|NOV(?:EMBER)?|DEC(?:EMBER)?)\.?\s*([0-9]{1,2})([,\s""'’]*)([0-9]{4}|[0-9]{2})(?![0-9])", Opt, Timeout)]
    private static partial Regex MonthDate();

    /// <summary>Toplam etiketleri (yabancı fişler dahil); ara toplam, vergi, indirim ve adet satırları hariç.</summary>
    [GeneratedRegex(@"(?<![A-Z])(GENEL ?TOPLAM|TOPLAM|GRAND ?TOTAL|TOTAL|SUMME|SUMA|MONTANT D\S*|BALANCE DUE|BILL IS)(?![A-Z])", Opt, Timeout)]
    private static partial Regex TotalLabel();

    [GeneratedRegex(@"SUB|SOUS|ARA ?TOPLAM|KDV|TAX|VAT|TVA|MWST|PTU|PDV|IVA|GST|HST|DISC|INDIRIM|ITEM|QTY|NUMBER|ADET", Opt, Timeout)]
    private static partial Regex NotTotal();

    [GeneratedRegex(@"KART|KREDI|VISA|MASTERCARD|CARD|CARTE", Opt, Timeout)]
    private static partial Regex CardWord();

    [GeneratedRegex(@"PARA\s*UST|USTU", Opt, Timeout)]
    private static partial Regex Change();

    [GeneratedRegex(@"[A-Z]{3,}", Opt, Timeout)]
    private static partial Regex Letters3();
}
