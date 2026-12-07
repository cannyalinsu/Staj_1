namespace Mizan.Domain.Reading;

/// <summary>OCR'dan gelen bir yazı satırı: merkez, yükseklik, genişlik ve eğim (radyan).</summary>
public sealed record OcrLine(string Text, double Cx, double Cy, double Height, double Width = 0, double Angle = 0);

/// <summary>Flutter: lib/domain/ocr_rows.dart; aynı girdi aynı sonucu vermeli.</summary>
public static class OcrRows
{
    /// <summary>
    /// OCR satırlarını fişteki gerçek satırlara birleştirir. Etiket ile tutar ayrı blok gelir ("TOPLAM" ... "*276,00");
    /// fotoğraf eğikse aynı satırdakiler farklı yükseklikte görünür. Önce ortanca eğimle merkezler düzeltilir,
    /// sonra dikeyde kümelenir.
    /// </summary>
    public static string Join(IReadOnlyList<OcrLine> lines)
    {
        ArgumentNullException.ThrowIfNull(lines);
        if (lines.Count == 0) return "";

        // Eğim: uzun satırların açılarının ortancası (kısa parçaların açısı güvenilmez).
        var angles = lines.Where(l => l.Width > l.Height * 2).Select(l => l.Angle).Order().ToList();
        var a = angles.Count == 0 ? 0 : angles[angles.Count / 2];
        var (c, s) = (Math.Cos(-a), Math.Sin(-a));
        var items = lines
            .Select(l => (l.Text, X: l.Cx * c - l.Cy * s, Y: l.Cx * s + l.Cy * c, H: l.Height))
            .OrderBy(i => i.Y)
            .ToList();

        var rows = new List<List<(string Text, double X, double Y, double H)>>();
        foreach (var it in items)
        {
            if (rows.Count > 0)
            {
                var row = rows[^1];
                var y = row.Sum(r => r.Y) / row.Count;
                var h = row.Max(r => Math.Max(0, r.H));
                if (Math.Abs(it.Y - y) < h * 0.6)
                {
                    row.Add(it);
                    continue;
                }
            }
            rows.Add([it]);
        }
        return string.Join('\n', rows.Select(r => string.Join(' ', r.OrderBy(x => x.X).Select(x => x.Text))));
    }
}
