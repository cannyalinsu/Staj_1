using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using Mizan.Domain.Books;

namespace Mizan.Domain.Banking;

/// <summary>Dosyadan okunmuş bir tablo satırı. <see cref="Number"/>: dosyadaki satır numarası (1'den), hata iletisi için.</summary>
public sealed record SheetRow(int Number, IReadOnlyList<string> Cells);

/// <summary>Ekstreden okunan hareket. Tutar işaretli: artı giriş (tahsilat), eksi çıkış (ödeme).</summary>
public sealed record StatementRow(int Number, DateOnly Date, string Description, decimal Amount, decimal? Balance);

/// <summary>Okunamayan satır ve nedeni.</summary>
public sealed record StatementProblem(int Number, string Reason);

public sealed record StatementParse(IReadOnlyList<StatementRow> Rows, IReadOnlyList<StatementProblem> Problems);

/// <summary>
/// Banka ekstresi tablosunu (CSV ya da Excel'den) hareketlere çevirir. Bankaların düzeni farklıdır; başlık satırı ilk
/// satırlarda aranır ve sütunlar adından tanınır: tarih, açıklama, tutar (ya da ayrı borç/alacak sütunları), bakiye.
/// Ayrı sütunlarda müşteri ekstresi kuralı geçerlidir: borç = hesaptan çıkış, alacak = hesaba giriş.
/// Sayılar Türkçe biçimde okunur ("1.234,56"); Excel'in tarih seri numarası da tarih sayılır.
/// </summary>
public static partial class StatementTable
{
    /// <summary>Bir dosyada en çok hareket.</summary>
    public const int MaxRows = 5_000;

    /// <summary>Başlık satırı bu kadar satır içinde aranır (üstte hesap bilgisi olabilir).</summary>
    private const int HeaderSearch = 40;

    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

    private sealed record Columns(int Date, int Description, int Amount, int Debit, int Credit, int Balance, int Sign);

    /// <exception cref="DomainException">Başlık satırı bulunamadı ya da hareket sayısı sınırı aşıldı.</exception>
    public static StatementParse Parse(IReadOnlyList<SheetRow> rows)
    {
        ArgumentNullException.ThrowIfNull(rows);
        var headerAt = -1;
        Columns? cols = null;
        for (var i = 0; i < rows.Count && i < HeaderSearch; i++)
        {
            cols = Header(rows[i].Cells);
            if (cols is not null)
            {
                headerAt = i;
                break;
            }
        }
        if (cols is null)
            throw new DomainException("Ekstrede başlık satırı bulunamadı: tarih, açıklama ve tutar (ya da borç/alacak) sütunları olmalı.");

        var output = new List<StatementRow>();
        var problems = new List<StatementProblem>();
        for (var i = headerAt + 1; i < rows.Count; i++)
        {
            var row = rows[i];
            var cells = row.Cells;
            if (cells.All(string.IsNullOrWhiteSpace)) continue;
            var dateText = Cell(cells, cols.Date);
            if (dateText.Length == 0) continue;   // devreden bakiye, toplam, dipnot satırları
            if (!TryDate(dateText, out var date))
            {
                // Tutarsız satır ("Devreden bakiye") sessizce atlanır; tutarlı satırın tarihi okunamıyorsa bildirilir.
                if (HasAmount(cells, cols)) problems.Add(new(row.Number, $"tarih okunamadı ({Short(dateText)})"));
                continue;
            }

            decimal amount;
            if (cols.Amount >= 0)
            {
                var text = Cell(cells, cols.Amount);
                if (!TryAmount(text, out amount))
                {
                    problems.Add(new(row.Number, $"tutar okunamadı ({Short(text)})"));
                    continue;
                }
                if (cols.Sign >= 0)
                {
                    var sign = Norm(Cell(cells, cols.Sign));
                    if (sign.StartsWith('B')) amount = -Math.Abs(amount);
                    else if (sign.StartsWith('A')) amount = Math.Abs(amount);
                }
            }
            else
            {
                var debitText = Cell(cells, cols.Debit);
                var creditText = Cell(cells, cols.Credit);
                var debit = 0m;
                var credit = 0m;
                if ((debitText.Length > 0 && !TryAmount(debitText, out debit)) || (creditText.Length > 0 && !TryAmount(creditText, out credit)))
                {
                    problems.Add(new(row.Number, "borç ya da alacak tutarı okunamadı"));
                    continue;
                }
                debit = Math.Abs(debit);
                credit = Math.Abs(credit);
                if (debit > 0 && credit > 0)
                {
                    problems.Add(new(row.Number, "satırda hem borç hem alacak var"));
                    continue;
                }
                amount = credit - debit;
            }
            if (amount == 0) continue;
            if (Math.Abs(amount) > ManualEntry.AmountMax)
            {
                problems.Add(new(row.Number, "tutar çok büyük"));
                continue;
            }
            if (Math.Abs(amount - Money.R2(amount)) >= 0.0001m)
            {
                problems.Add(new(row.Number, "tutar kuruştan küçük basamak içeriyor"));
                continue;
            }
            amount = Money.R2(amount);

            decimal? balance = null;
            if (cols.Balance >= 0 && TryAmount(Cell(cells, cols.Balance), out var b) && Math.Abs(b) <= ManualEntry.AmountMax)
                balance = Money.R2(b);

            if (output.Count >= MaxRows) throw new DomainException($"Bir ekstrede en çok {MaxRows:N0} hareket olabilir; dosyayı bölün.");
            output.Add(new(row.Number, date, Description(Cell(cells, cols.Description)), amount, balance));
        }
        return new(output, problems);
    }

    /// <summary>Açıklamayı fiş açıklamasına sığdırır: denetim karakterleri ve fazla boşluk atılır, uzunsa kesilir.</summary>
    public static string Description(string text)
    {
        ArgumentNullException.ThrowIfNull(text);
        var sb = new StringBuilder(text.Length);
        var space = false;
        foreach (var ch in text)
        {
            if (char.IsWhiteSpace(ch) || char.IsControl(ch))
            {
                space = sb.Length > 0;
                continue;
            }
            if (space) sb.Append(' ');
            space = false;
            sb.Append(ch);
        }
        var clean = sb.ToString();
        if (clean.Length == 0) return "(açıklamasız)";
        return clean.Length <= ManualEntry.DescriptionMax ? clean : clean[..ManualEntry.DescriptionMax];
    }

    private static Columns? Header(IReadOnlyList<string> cells)
    {
        int date = -1, dateScore = 0, desc = -1, amount = -1, debit = -1, credit = -1, balance = -1, sign = -1;
        for (var i = 0; i < cells.Count; i++)
        {
            var h = Norm(cells[i]);
            if (h.Length == 0) continue;
            if (h.Contains("BAKIYE", StringComparison.Ordinal))
            {
                if (balance < 0) balance = i;
                continue;
            }
            var score = h.Contains("ISLEM TARIHI", StringComparison.Ordinal) ? 3
                : h.Contains("TARIH", StringComparison.Ordinal) && !h.Contains("VALOR", StringComparison.Ordinal) ? 2
                : h.Contains("VALOR", StringComparison.Ordinal) ? 1 : 0;
            if (score > dateScore)
            {
                date = i;
                dateScore = score;
                continue;
            }
            if (score > 0) continue;
            if (h is "B A" or "BA" or "BORC ALACAK" or "B A GOSTERGESI")
            {
                sign = i;
                continue;
            }
            if (desc < 0 && (h.Contains("ACIKLAMA", StringComparison.Ordinal) || h.Contains("DETAY", StringComparison.Ordinal)))
            {
                desc = i;
                continue;
            }
            if (debit < 0 && (h.StartsWith("BORC", StringComparison.Ordinal) || h.StartsWith("CIKAN", StringComparison.Ordinal)
                || h.StartsWith("GIDEN", StringComparison.Ordinal) || h.Contains("PARA CIKISI", StringComparison.Ordinal)))
            {
                debit = i;
                continue;
            }
            if (credit < 0 && (h.StartsWith("ALACAK", StringComparison.Ordinal) || h.StartsWith("GIREN", StringComparison.Ordinal)
                || h.StartsWith("GELEN", StringComparison.Ordinal) || h.Contains("PARA GIRISI", StringComparison.Ordinal)))
            {
                credit = i;
                continue;
            }
            if (amount < 0 && (h.Contains("TUTAR", StringComparison.Ordinal) || h.Contains("MIKTAR", StringComparison.Ordinal)))
                amount = i;
        }
        if (date < 0 || desc < 0) return null;
        // Ayrı borç/alacak sütunları varsa onlar esastır; yoksa tek tutar sütunu.
        if (debit >= 0 && credit >= 0) return new(date, desc, -1, debit, credit, balance, -1);
        return amount >= 0 ? new(date, desc, amount, -1, -1, balance, sign) : null;
    }

    private static bool HasAmount(IReadOnlyList<string> cells, Columns cols) =>
        new[] { cols.Amount, cols.Debit, cols.Credit }.Any(i => i >= 0 && TryAmount(Cell(cells, i), out var a) && a != 0);

    private static string Cell(IReadOnlyList<string> cells, int index) =>
        index >= 0 && index < cells.Count ? cells[index]?.Trim() ?? "" : "";

    private static string Short(string text) => text.Length <= 20 ? text : text[..20] + "…";

    /// <summary>Başlık karşılaştırması için: büyük harf (tr-TR), Türkçe harfler Latin'e, harf/rakam dışı boşluk.</summary>
    public static string Norm(string? text)
    {
        if (string.IsNullOrWhiteSpace(text)) return "";
        var upper = text.ToUpper(Tr);
        var sb = new StringBuilder(upper.Length);
        var space = false;
        foreach (var ch in upper)
        {
            var c = ch switch
            {
                'Ç' => 'C',
                'Ğ' => 'G',
                'İ' or 'I' => 'I',
                'Ö' => 'O',
                'Ş' => 'S',
                'Ü' => 'U',
                'Â' => 'A',
                'Î' => 'I',
                'Û' => 'U',
                _ => ch,
            };
            if (c is (>= 'A' and <= 'Z') or (>= '0' and <= '9'))
            {
                if (space && sb.Length > 0) sb.Append(' ');
                space = false;
                sb.Append(c);
            }
            else
            {
                space = true;
            }
        }
        return sb.ToString();
    }

    /// <summary>
    /// Tutar: Türkçe biçim önce ("1.234,56", "-12,5", "1.234"), sonra noktalı ondalık ("1234.56"), virgül binlikli
    /// ("1,234.56"). Eksi işareti başta ya da sonda, ya da parantez; "TL", "TRY", "₺" atılır.
    /// </summary>
    public static bool TryAmount(string? text, out decimal amount)
    {
        amount = 0;
        if (string.IsNullOrWhiteSpace(text)) return false;
        var s = text.Trim().Replace("TRY", "", StringComparison.OrdinalIgnoreCase).Replace("TL", "", StringComparison.OrdinalIgnoreCase)
            .Replace("₺", "", StringComparison.Ordinal).Replace(" ", "", StringComparison.Ordinal).Replace(" ", "", StringComparison.Ordinal);
        var negative = false;
        if (s.Length > 1 && s[0] == '(' && s[^1] == ')')
        {
            negative = true;
            s = s[1..^1];
        }
        if (s.EndsWith('-'))
        {
            negative = !negative;
            s = s[..^1];
        }
        if (s.StartsWith('-'))
        {
            negative = !negative;
            s = s[1..];
        }
        else if (s.StartsWith('+'))
        {
            s = s[1..];
        }
        if (s.Length == 0 || s.Length > 30) return false;

        if (s.Contains(',', StringComparison.Ordinal))
            s = s.LastIndexOf('.') > s.LastIndexOf(',')
                ? s.Replace(",", "", StringComparison.Ordinal)
                : s.Replace(".", "", StringComparison.Ordinal).Replace(',', '.');
        else if (Thousands().IsMatch(s))
            s = s.Replace(".", "", StringComparison.Ordinal);

        if (!Plain().IsMatch(s) || !decimal.TryParse(s, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out amount))
            return false;
        if (negative) amount = -amount;
        return true;
    }

    private static readonly string[] DateFormats =
        ["dd.MM.yyyy", "d.M.yyyy", "dd/MM/yyyy", "d/M/yyyy", "dd-MM-yyyy", "d-M-yyyy", "yyyy-MM-dd"];

    /// <summary>Tarih: gün.ay.yıl (saat varsa atılır), yyyy-MM-dd ya da Excel seri numarası. Yıl 2000-2100.</summary>
    public static bool TryDate(string? text, out DateOnly date)
    {
        date = default;
        if (string.IsNullOrWhiteSpace(text)) return false;
        var s = text.Trim();
        var cut = s.IndexOfAny([' ', 'T']);
        if (cut > 0) s = s[..cut];
        if (DateOnly.TryParseExact(s, DateFormats, CultureInfo.InvariantCulture, DateTimeStyles.None, out date))
            return date.Year is >= 2000 and <= 2100;
        // Excel seri numarası (gün; kesir saat). 36526 = 1.1.2000, 73051 = 1.1.2100.
        if (TryAmount(s, out var serial) && serial >= 36526 && serial < 73051)
        {
            date = DateOnly.FromDateTime(DateTime.FromOADate((double)Math.Floor(serial)));
            return true;
        }
        return false;
    }

    [GeneratedRegex(@"^[0-9]{1,3}(\.[0-9]{3})+$")]
    private static partial Regex Thousands();

    [GeneratedRegex(@"^[0-9]+(\.[0-9]+)?$")]
    private static partial Regex Plain();
}
