using Mizan.Domain.Reading;
using RapidOcrNet;
using SkiaSharp;

namespace Mizan.Infrastructure.Documents;

/// <summary>Fotoğraftaki yazı satırları (sunucuda OCR).</summary>
public interface ITextRecognizer
{
    /// <summary>Okunan satırlar, görüntü koordinatlarında; yazı yoksa boş.</summary>
    /// <exception cref="OperationCanceledException">Süre doldu.</exception>
    IReadOnlyList<OcrLine> Recognize(SKBitmap bitmap, CancellationToken ct);
}

/// <summary>
/// PaddleOCR PP-OCRv5 latin modelleri (ONNX, Apache-2.0; RapidOcrNet paketiyle <c>models/v5</c>'e kopyalanır).
/// Modeller ilk okumada yüklenir. Okumalar sırayla: ONNX bir okumada zaten bütün çekirdekleri kullanır.
/// </summary>
public sealed class RapidTextRecognizer : ITextRecognizer, IDisposable
{
    /// <summary>Yatık kutu: yüksekliği genişliğinin bu katından fazla.</summary>
    private const double Tall = 1.5;

    /// <summary>Sınıflandırıcının satırı ters saydığı en düşük güven (kütüphanenin çevirme eşiği).</summary>
    private const float Flip = 0.9f;

    private readonly Lazy<RapidOcr> _ocr = new(Load, LazyThreadSafetyMode.ExecutionAndPublication);
    private readonly Lock _gate = new();

    public IReadOnlyList<OcrLine> Recognize(SKBitmap bitmap, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(bitmap);
        lock (_gate)
        {
            var lines = Detect(bitmap, ct);
            // Yön bilgisi (EXIF) yüklemede atılır: dik çekilmiş fotoğraf yan yatık gelebilir. Kutuların çoğu yatıksa
            // görüntü çevrilip yeniden okunur.
            if (lines.Count(l => l.Height > l.Width * Tall) <= lines.Count / 2) return lines;
            using var turned = Rotate90(bitmap);
            var again = Detect(turned, ct);
            return again.Count > 0 ? again : lines;
        }
    }

    /// <summary>
    /// Ters (180°) satırı modelin yön sınıflandırıcısı çevirip okur, ama konumu ters kalır: satırların çoğu ters
    /// bulunduysa sayfa terstir, konumlar da çevrilir (yoksa satır sırası ve sol-sağ ters birleşir).
    /// </summary>
    private List<OcrLine> Detect(SKBitmap bitmap, CancellationToken ct)
    {
        var blocks = _ocr.Value.Detect(bitmap, RapidOcrOptions.Default, ct).TextBlocks
            .Where(b => b.BoxPoints is { Length: 4 } && !string.IsNullOrWhiteSpace(b.Text))
            .ToList();
        var upsideDown = blocks.Count(b => b.AngleIndex == 1 && b.AngleScore >= Flip) > blocks.Count / 2;
        return [.. blocks.Select(Line).Select(l => upsideDown ? l with { Cx = -l.Cx, Cy = -l.Cy } : l)];
    }

    /// <summary>Kutunun köşeleri (sol üstten saat yönünde): merkez, genişlik, yükseklik, eğim.</summary>
    private static OcrLine Line(TextBlock b)
    {
        var p = b.BoxPoints;
        double dx = p[1].X - p[0].X, dy = p[1].Y - p[0].Y;
        double hx = p[3].X - p[0].X, hy = p[3].Y - p[0].Y;
        return new OcrLine(b.Text.Trim(), p.Average(q => (double)q.X), p.Average(q => (double)q.Y),
            Math.Sqrt(hx * hx + hy * hy), Math.Sqrt(dx * dx + dy * dy), Math.Atan2(dy, dx));
    }

    private static SKBitmap Rotate90(SKBitmap source)
    {
        var turned = new SKBitmap(source.Height, source.Width);
        using var canvas = new SKCanvas(turned);
        canvas.Translate(turned.Width, 0);
        canvas.RotateDegrees(90);
        using var image = SKImage.FromBitmap(source);
        canvas.DrawImage(image, 0, 0, SKSamplingOptions.Default);
        return turned;
    }

    private static RapidOcr Load()
    {
        var folder = Path.Combine(AppContext.BaseDirectory, "models", "v5");
        var ocr = new RapidOcr();
        try
        {
            ocr.InitModels(
                Path.Combine(folder, "ch_PP-OCRv5_mobile_det.onnx"),
                Path.Combine(folder, "ch_PP-LCNet_x0_25_textline_ori_cls_mobile.onnx"),
                Path.Combine(folder, "latin_PP-OCRv5_rec_mobile_infer.onnx"),
                Path.Combine(folder, "ppocrv5_latin_dict.txt"),
                // Çekirdeklerin yarısı: OCR sürerken web devreleri ve diğer istekler yanıt verebilsin.
                numThread: Math.Max(1, Environment.ProcessorCount / 2));
            return ocr;
        }
        catch
        {
            ocr.Dispose();
            throw;
        }
    }

    public void Dispose()
    {
        lock (_gate)
        {
            if (_ocr.IsValueCreated) _ocr.Value.Dispose();
        }
    }
}
