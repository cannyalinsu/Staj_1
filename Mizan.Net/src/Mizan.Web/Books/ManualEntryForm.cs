using System.Globalization;
using Mizan.Domain.Books;
using Mizan.Infrastructure.Books;
using Mizan.Web.Documents;

namespace Mizan.Web.Books;

/// <summary>
/// Elle fiş formu. Tutarlar Türkçe biçimde ("1.234,56"; ayrıştırma <see cref="MemberDocumentForm.TryParseAmount"/>);
/// boş satırlar yok sayılır. Kural denetimi (borç = alacak, hesap kodu) <see cref="ManualEntry"/>'de.
/// </summary>
public sealed class ManualEntryForm
{
    /// <summary>Formda en az bu kadar satır gösterilir.</summary>
    public const int VisibleLines = 6;

    /// <summary>"Satır ekle" bir seferde bu kadar boş satır ekler.</summary>
    public const int AddLines = 4;

    public uint Version { get; set; }

    /// <summary>yyyy-MM-dd (tarih alanının biçimi).</summary>
    public string? Date { get; set; }
    public string? Description { get; set; }
    public List<LineInput> Lines { get; set; } = [];

    /// <summary>"kaydet" ya da "satir" (kaydetmeden boş satır ekler).</summary>
    public string? Action { get; set; }

    public sealed class LineInput
    {
        public string? Account { get; set; }
        public string? Debit { get; set; }
        public string? Credit { get; set; }
        public string? Note { get; set; }
    }

    public static ManualEntryForm New(DateOnly today) => new() { Date = today.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) };

    public static ManualEntryForm From(ManualView view)
    {
        ArgumentNullException.ThrowIfNull(view);
        var e = view.Entry;
        return new()
        {
            Version = view.Version,
            Date = e.Date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
            Description = e.Description,
            Lines = [.. e.Lines.Select(l => new LineInput
            {
                Account = l.Account,
                Debit = l.Debit > 0 ? MemberDocumentForm.Format(l.Debit) : null,
                Credit = l.Credit > 0 ? MemberDocumentForm.Format(l.Credit) : null,
                Note = l.Note,
            })],
        };
    }

    /// <summary>Boş satır ekler: en az <see cref="VisibleLines"/>, dolu satırlardan sonra iki boş (en çok <see cref="ManualEntry.LinesMax"/>).</summary>
    public void Pad(int extra = 0)
    {
        Lines = [.. Lines.Take(ManualEntry.LinesMax)];
        var filled = Lines.Count(l => !IsEmpty(l));
        var want = Math.Min(ManualEntry.LinesMax, Math.Max(Math.Max(VisibleLines, Lines.Count), filled + 2) + extra);
        while (Lines.Count < want) Lines.Add(new LineInput());
    }

    /// <summary>Dolu satırların borç ve alacak toplamı (ayrıştırılamayanlar sayılmaz): ekranda gösterilir.</summary>
    public (decimal Debit, decimal Credit) Totals()
    {
        decimal debit = 0, credit = 0;
        foreach (var l in Lines)
        {
            if (TryAmount(l.Debit, out var d) && d is { } dv) debit += dv;
            if (TryAmount(l.Credit, out var c) && c is { } cv) credit += cv;
        }
        return (debit, credit);
    }

    /// <summary>Servis girdisine çevirir; biçim hataları <paramref name="errors"/>'a yazılır, varsa null.</summary>
    public ManualInput? ToInput(List<string> errors)
    {
        ArgumentNullException.ThrowIfNull(errors);
        if (!DateOnly.TryParseExact((Date ?? "").Trim(), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var date))
            errors.Add("Fiş tarihi geçersiz.");
        var lines = new List<ManualLine>();
        for (var i = 0; i < Lines.Count && i < ManualEntry.LinesMax + 1; i++)
        {
            var l = Lines[i];
            // Boş satır da gider (kural onu atlar): hata iletisindeki satır numarası ekrandakiyle aynı kalsın.
            if (IsEmpty(l))
            {
                lines.Add(new ManualLine("", 0, 0, ""));
                continue;
            }
            if (!TryAmount(l.Debit, out var debit) || !TryAmount(l.Credit, out var credit))
            {
                errors.Add($"{i + 1}. satır: tutar geçersiz (ör. 1.234,56).");
                continue;
            }
            lines.Add(new ManualLine(l.Account ?? "", debit ?? 0, credit ?? 0, l.Note ?? ""));
        }
        return errors.Count > 0 ? null : new ManualInput(date, Description ?? "", lines);
    }

    /// <summary>Tutar ayrıştırma; sınır üstü (<see cref="ManualEntry.AmountMax"/>) geçersiz: toplamda decimal taşmasın (200 satır × sınır sığar).</summary>
    private static bool TryAmount(string? text, out decimal? value) =>
        MemberDocumentForm.TryParseAmount(text, out value) && (value is not { } v || Math.Abs(v) <= ManualEntry.AmountMax);

    private static bool IsEmpty(LineInput l) =>
        string.IsNullOrWhiteSpace(l.Account) && string.IsNullOrWhiteSpace(l.Debit) && string.IsNullOrWhiteSpace(l.Credit)
        && string.IsNullOrWhiteSpace(l.Note);
}
