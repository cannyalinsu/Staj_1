using Microsoft.Extensions.Logging;
using Mizan.Domain.Documents;
using Mizan.Domain.Reading;
using SkiaSharp;
using UglyToad.PdfPig;
using UglyToad.PdfPig.Content;
using ZXing;
using ZXing.Common;

namespace Mizan.Infrastructure.Documents;

/// <summary>Yüklenen dosyadan OCR'sız okuma: UBL-TR XML, PDF metin katmanı, GİB karekodu.</summary>
public interface IDocumentReader
{
    /// <summary>Okunamazsa null; okuma hatası yüklemeyi hiçbir zaman durdurmaz.</summary>
    ReadResult? Read(CleanFile file);
}

public sealed partial class DocumentReader(ILogger<DocumentReader> log) : IDocumentReader
{
    /// <summary>Karekod aramak için çözülecek en büyük görüntü (piksel); daha büyüğü küçültülerek çözülür.</summary>
    internal const int MaxPixels = 12_000_000;

    /// <summary>Taranacak en çok PDF sayfası ve sayfa başına görüntü: karekod ve özet ilk sayfadadır.</summary>
    internal const int MaxPages = 3;
    internal const int MaxImagesPerPage = 8;

    /// <summary>Aynı anda en çok iki PDF/görüntü okuması (bellek ve işlemci); sıra gelmezse okumadan geçilir.</summary>
    private static readonly SemaphoreSlim Gate = new(2, 2);

    internal static readonly TimeSpan GateWait = TimeSpan.FromSeconds(10);

    public ReadResult? Read(CleanFile file)
    {
        ArgumentNullException.ThrowIfNull(file);
        if (!Gate.Wait(GateWait))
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
                _ => FindQr(file.Data),
            };
        }
#pragma warning disable CA1031 // Okuyucu kütüphanesi bozuk dosyada her türlü hata atabilir; dosya yine yüklenir, elle girilir.
        catch (Exception e) when (e is not OutOfMemoryException)
#pragma warning restore CA1031
        {
            // Yalnız hata türü yazılır: kütüphane iletisi belgeden parça (kişisel veri) taşıyabilir.
            var error = e.GetType().Name;
            LogReadFailed(log, file.Kind, error);
            return null;
        }
        finally
        {
            Gate.Release();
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

    /// <summary>Görüntüde GİB karekodu; yoksa ya da çözülemezse null.</summary>
    internal static ReadResult? FindQr(byte[] data)
    {
        using var codec = SKCodec.Create(new SKMemoryStream(data));
        if (codec is null) return null;
        var (w, h) = (codec.Info.Width, codec.Info.Height);
        if (w <= 0 || h <= 0 || w > JpegImage.MaxSide || h > JpegImage.MaxSide) return null;

        // Büyük JPEG çözülürken küçültülür (kodlayıcı 1/2, 1/4, 1/8 destekler); PNG zaten 10 MB'ı aşamaz.
        var scale = Math.Min(1f, MathF.Sqrt(MaxPixels / ((float)w * h)));
        var size = codec.GetScaledDimensions(scale);
        if ((long)size.Width * size.Height > MaxPixels * 2L) return null;
        var info = new SKImageInfo(size.Width, size.Height, SKColorType.Rgba8888, SKAlphaType.Unpremul);
        using var bitmap = new SKBitmap(info);
        var result = codec.GetPixels(info, bitmap.GetPixels());
        if (result is not (SKCodecResult.Success or SKCodecResult.IncompleteInput)) return null;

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

    [LoggerMessage(Level = LogLevel.Warning, Message = "Okuyucu meşgul; {Kind} dosyası okunmadan yüklendi.")]
    private static partial void LogBusy(ILogger logger, FileKind kind);
}
