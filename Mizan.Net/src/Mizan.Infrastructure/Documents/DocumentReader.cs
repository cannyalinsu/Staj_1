using Microsoft.Extensions.Logging;
using Mizan.Domain.Documents;
using Mizan.Domain.Reading;
using SkiaSharp;
using UglyToad.PdfPig;
using UglyToad.PdfPig.Content;
using ZXing;
using ZXing.Common;

namespace Mizan.Infrastructure.Documents;

/// <summary>Yüklenen dosyadan okuma: UBL-TR XML, PDF metin katmanı, GİB karekodu; karekodsuz fotoğrafta OCR.</summary>
public interface IDocumentReader
{
    /// <summary>Okunamazsa null; okuma hatası ya da iptal yüklemeyi hiçbir zaman durdurmaz.</summary>
    ReadResult? Read(CleanFile file, CancellationToken ct = default);
}

public sealed partial class DocumentReader(ILogger<DocumentReader> log, ITextRecognizer text) : IDocumentReader
{
    /// <summary>Bir fotoğrafın OCR'ı için en uzun süre (sıra geldikten sonra); dolarsa belge elle girilir.</summary>
    internal static readonly TimeSpan OcrTimeout = TimeSpan.FromSeconds(20);

    /// <summary>OCR sırası için en uzun bekleme; dolarsa OCR'sız yüklenir.</summary>
    internal static readonly TimeSpan OcrWait = TimeSpan.FromSeconds(5);

    /// <summary>
    /// OCR'a verilen görüntünün en çok pikseli: algılayıcı zaten uzun kenarı 1024'e indirir, satırlar bu kopyadan
    /// kesilir. Bellek ve süre sınırı; veri setinde 8 MP doğruluğu değiştirmedi, 4 MP bir toplamı kaçırdı.
    /// </summary>
    internal const int OcrPixels = 8_000_000;

    /// <summary>
    /// OCR aynı anda yalnız bir tane, <see cref="Gate"/>'ten ayrı: uzun süren OCR, XML/PDF/karekod okumalarının
    /// yerini tutmaz.
    /// </summary>
    private static readonly SemaphoreSlim OcrGate = new(1, 1);

    /// <summary>Karekod aramak için çözülecek en büyük görüntü (piksel); daha büyüğü küçültülerek çözülür.</summary>
    internal const int MaxPixels = 12_000_000;

    /// <summary>Taranacak en çok PDF sayfası ve sayfa başına görüntü: karekod ve özet ilk sayfadadır.</summary>
    internal const int MaxPages = 3;
    internal const int MaxImagesPerPage = 8;

    /// <summary>Aynı anda en çok iki PDF/görüntü okuması (bellek ve işlemci); sıra gelmezse okumadan geçilir.</summary>
    private static readonly SemaphoreSlim Gate = new(2, 2);

    internal static readonly TimeSpan GateWait = TimeSpan.FromSeconds(10);

    public ReadResult? Read(CleanFile file, CancellationToken ct = default)
    {
        ArgumentNullException.ThrowIfNull(file);
        SKBitmap? ocrImage = null;
        try
        {
            var read = Guarded(file.Kind, () =>
            {
                if (!Gate.Wait(GateWait, ct))
                {
                    LogBusy(log, file.Kind);
                    return null;
                }
                try
                {
                    return file.Kind switch
                    {
                        FileKind.Xml => UblReader.Read(file.Data),
                        FileKind.Pdf => ReadPdf(file.Data),
                        _ => ReadImage(file.Data, out ocrImage),
                    };
                }
                finally
                {
                    Gate.Release();
                }
            });
            return read ?? (ocrImage is null ? null : Guarded(file.Kind, () => Recognize(ocrImage, ct)));
        }
        finally
        {
            ocrImage?.Dispose();
        }
    }

    /// <summary>Okuyucu hatası yakalanır: dosya yine yüklenir, elle girilir.</summary>
    private ReadResult? Guarded(FileKind kind, Func<ReadResult?> read)
    {
        try
        {
            return read();
        }
#pragma warning disable CA1031 // Okuyucu kütüphanesi bozuk dosyada her türlü hata atabilir; dosya yine yüklenir, elle girilir.
        catch (Exception e) when (e is not OutOfMemoryException)
#pragma warning restore CA1031
        {
            // Yalnız hata türü yazılır: kütüphane iletisi belgeden parça (kişisel veri) taşıyabilir.
            var error = e.GetType().Name;
            LogReadFailed(log, kind, error);
            return null;
        }
    }

    /// <summary>Önce karekod (kesin), ünvan metinden; karekod yoksa metin katmanı.</summary>
    private static ReadResult? ReadPdf(byte[] data)
    {
        using var pdf = PdfDocument.Open(data, new ParsingOptions
        {
            UseLenientParsing = false,
            SkipMissingFonts = true,
            FilterProvider = new PdfFilterBudget(),
        });
        var lines = new List<string>();
        ReadResult? qr = null;
        foreach (var page in pdf.GetPages().Take(MaxPages))
        {
            lines.AddRange(Lines(page));
            if (qr is null)
            {
                foreach (var image in page.GetImages().Take(MaxImagesPerPage))
                {
                    // Çözmeden önce boyut: dev görüntü PNG'ye çevrilirken bellek tüketmesin.
                    if (image.WidthInSamples <= 0 || image.HeightInSamples <= 0
                        || (long)image.WidthInSamples * image.HeightInSamples > MaxPixels) continue;
                    var bytes = image.TryGetPng(out var png) ? png : image.RawBytes.ToArray();
                    if ((qr = FindQr(bytes)) is not null) break;
                }
            }
        }
        var text = InvoiceTextReader.Parse(lines);
        if (qr is null) return text;
        return qr with { PartyName = text?.PartyName };
    }

    /// <summary>Sözcükler satırlara: aynı yükseklikteki sözcükler soldan sağa (tablo hücreleri de aynı satıra düşer).</summary>
    internal static IEnumerable<string> Lines(Page page)
    {
        var rows = new List<(double Y, double H, List<Word> Words)>();
        foreach (var w in page.GetWords().OrderByDescending(w => w.BoundingBox.Bottom).ThenBy(w => w.BoundingBox.Left))
        {
            var y = w.BoundingBox.Bottom;
            var h = Math.Max(w.BoundingBox.Height, 1);
            var row = rows.Count > 0 && Math.Abs(rows[^1].Y - y) <= Math.Min(rows[^1].H, h) * 0.5 ? rows[^1] : default;
            if (row.Words is null) rows.Add((y, h, [w]));
            else row.Words.Add(w);
        }
        return rows.Select(r => string.Join(' ', r.Words.OrderBy(w => w.BoundingBox.Left).Select(w => w.Text)));
    }

    /// <summary>
    /// Fotoğraf: önce karekod (kesin). Yoksa OCR için küçültülmüş kopya verilir (<see cref="Recognize"/>); tam
    /// görüntü hemen bırakılır.
    /// </summary>
    private static ReadResult? ReadImage(byte[] data, out SKBitmap? ocrImage)
    {
        ocrImage = null;
        using var bitmap = Decode(data);
        if (bitmap is null) return null;
        if (FindQr(bitmap) is { } qr) return qr;
        ocrImage = Shrink(bitmap, OcrPixels);
        return null;
    }

    /// <summary>Yazıdan okuma (alanlar "kontrol et" işaretli gelebilir). Sıra dolu ya da süre biterse null.</summary>
    private ReadResult? Recognize(SKBitmap image, CancellationToken ct)
    {
        if (!OcrGate.Wait(OcrWait, ct))
        {
            LogOcrBusy(log);
            return null;
        }
        try
        {
            using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
            timeout.CancelAfter(OcrTimeout);
            // Yalnız ünvan gibi bir satır okunduysa (fiş değil) okunmamış sayılır.
            return ReceiptReader.Parse(OcrRows.Join(text.Recognize(image, timeout.Token))) is { IsEmpty: false } read ? read : null;
        }
        finally
        {
            OcrGate.Release();
        }
    }

    /// <summary>En çok <paramref name="pixels"/> piksellik kopya (oran korunur).</summary>
    private static SKBitmap Shrink(SKBitmap source, int pixels)
    {
        var scale = Math.Min(1, Math.Sqrt(pixels / ((double)source.Width * source.Height)));
        var info = source.Info.WithSize(Math.Max(1, (int)(source.Width * scale)), Math.Max(1, (int)(source.Height * scale)));
        var copy = new SKBitmap(info);
        if (source.ScalePixels(copy, new SKSamplingOptions(SKFilterMode.Linear, SKMipmapMode.Linear))) return copy;
        copy.Dispose();
        throw new InvalidOperationException("Görüntü küçültülemedi.");
    }

    /// <summary>Görüntüde GİB karekodu; yoksa ya da çözülemezse null.</summary>
    internal static ReadResult? FindQr(byte[] data)
    {
        using var bitmap = Decode(data);
        return bitmap is null ? null : FindQr(bitmap);
    }

    /// <summary>
    /// Görüntüyü çözer; büyük JPEG çözülürken küçültülür (kodlayıcı 1/2, 1/4, 1/8 destekler), PNG zaten 10 MB'ı aşamaz.
    /// Çözülemezse null.
    /// </summary>
    private static SKBitmap? Decode(byte[] data)
    {
        using var codec = SKCodec.Create(new SKMemoryStream(data));
        if (codec is null) return null;
        var (w, h) = (codec.Info.Width, codec.Info.Height);
        if (w <= 0 || h <= 0 || w > JpegImage.MaxSide || h > JpegImage.MaxSide) return null;

        var scale = Math.Min(1f, MathF.Sqrt(MaxPixels / ((float)w * h)));
        var size = codec.GetScaledDimensions(scale);
        // PNG çözülürken küçültülemez: sınırı aşan görüntü okunmaz (bellek).
        if ((long)size.Width * size.Height > MaxPixels) return null;
        var info = new SKImageInfo(size.Width, size.Height, SKColorType.Rgba8888, SKAlphaType.Unpremul);
        var bitmap = new SKBitmap(info);
        var result = codec.GetPixels(info, bitmap.GetPixels());
        if (result is SKCodecResult.Success or SKCodecResult.IncompleteInput) return bitmap;
        bitmap.Dispose();
        return null;
    }

    private static ReadResult? FindQr(SKBitmap bitmap)
    {
        var info = bitmap.Info;
        var source = new RGBLuminanceSource(bitmap.GetPixelSpan().ToArray(), info.Width, info.Height, RGBLuminanceSource.BitmapFormat.RGBA32);
        var reader = new BarcodeReaderGeneric
        {
            AutoRotate = true,
            Options = new DecodingOptions { PossibleFormats = [BarcodeFormat.QR_CODE], TryHarder = true, TryInverted = false },
        };
        // Görüntüde başka karekod da olabilir (ödeme, web adresi): GİB karekodu olanı alınır.
        foreach (var r in reader.DecodeMultiple(source) ?? [])
        {
            if (QrReader.Parse(r.Text) is { } read) return read;
        }
        return null;
    }

    [LoggerMessage(Level = LogLevel.Information, Message = "Belge dosyası okunamadı ({Kind}, {Error}); elle girilecek.")]
    private static partial void LogReadFailed(ILogger logger, FileKind kind, string error);

    [LoggerMessage(Level = LogLevel.Warning, Message = "OCR meşgul; fotoğraf yazısı okunmadan yüklendi.")]
    private static partial void LogOcrBusy(ILogger logger);

    [LoggerMessage(Level = LogLevel.Warning, Message = "Okuyucu meşgul; {Kind} dosyası okunmadan yüklendi.")]
    private static partial void LogBusy(ILogger logger, FileKind kind);
}
