using Microsoft.Extensions.Logging.Abstractions;
using Mizan.Domain.Documents;
using Mizan.Domain.Reading;
using Mizan.Infrastructure.Documents;
using Mizan.Tests.Shared;
using SkiaSharp;

namespace Mizan.Infrastructure.Tests;

/// <summary>Testlerin ortak OCR'ı: modeller bir kez yüklenir.</summary>
internal static class TestOcr
{
    public static readonly RapidTextRecognizer Recognizer = new();
}

/// <summary>Gerçek ONNX modelleriyle: fiş metni çizilir, fotoğraf gibi yüklenir, OCR ile okunur.</summary>
public sealed class TextRecognizerTests
{
    private static readonly DocumentReader Reader = new(NullLogger<DocumentReader>.Instance, TestOcr.Recognizer);

    private static readonly string Seller = Enumerable.Range(0, 10).Select(i => $"681045329{i}").First(Domain.TaxIds.TaxId.IsValidVkn);

    /// <summary>Yazar kasa fişi gibi: etiketler solda, tutarlar sağda.</summary>
    private static SKBitmap Receipt()
    {
        (string Left, string Right)[] rows =
        [
            ("KARDESLER MARKET", ""),
            ($"KADIKOY V.D. {Seller}", ""),
            ("TARIH: 03.12.2026", "SAAT: 14:22"),
            ("FIS NO: 0042", ""),
            ("EKMEK %1", "*101,00"),
            ("DETERJAN %20", "*120,00"),
            ("TOPKDV", "*21,00"),
            ("TOPLAM", "*221,00"),
            ("KREDI KARTI", "*221,00"),
        ];
        var bitmap = new SKBitmap(700, 120 + rows.Length * 56);
        using var canvas = new SKCanvas(bitmap);
        canvas.Clear(SKColors.White);
        using var font = new SKFont(SKTypeface.Default, 30);
        using var ink = new SKPaint { Color = SKColors.Black, IsAntialias = true };
        for (var i = 0; i < rows.Length; i++)
        {
            var y = 90 + i * 56;
            canvas.DrawText(rows[i].Left, 40, y, SKTextAlign.Left, font, ink);
            canvas.DrawText(rows[i].Right, 660, y, SKTextAlign.Right, font, ink);
        }
        return bitmap;
    }

    private static CleanFile Jpeg(SKBitmap bitmap)
    {
        using var image = SKImage.FromBitmap(bitmap);
        using var data = image.Encode(SKEncodedImageFormat.Jpeg, 90);
        return DocumentFile.Read("fis.jpg", data.ToArray());
    }

    private static SKBitmap Turn(SKBitmap source, int degrees)
    {
        var swap = degrees % 180 != 0;
        var turned = new SKBitmap(swap ? source.Height : source.Width, swap ? source.Width : source.Height);
        using var canvas = new SKCanvas(turned);
        canvas.Translate(turned.Width / 2f, turned.Height / 2f);
        canvas.RotateDegrees(degrees);
        canvas.Translate(-source.Width / 2f, -source.Height / 2f);
        using var image = SKImage.FromBitmap(source);
        canvas.DrawImage(image, 0, 0, SKSamplingOptions.Default);
        return turned;
    }

    private static void AssertReceipt(ReadResult? r)
    {
        Assert.NotNull(r);
        Assert.Equal(DocSource.Ocr, r.Source);
        Assert.Equal(Seller, r.PartyTaxId);
        Assert.Equal(new DateOnly(2026, 12, 3), r.Date);
        Assert.Equal("0042", r.Number);
        Assert.Equal(221m, r.Total);
        Assert.Equal([1, 20], r.Lines.Select(l => l.Rate));
        Assert.Equal(Payment.Card, r.Payment);
        Assert.DoesNotContain("total", r.Uncertain);
    }

    [Fact]
    public void KarekodsuzFisFotografiYazidanOkunur()
    {
        using var b = Receipt();
        AssertReceipt(Reader.Read(Jpeg(b), TestContext.Current.CancellationToken));
    }

    [Theory]
    [InlineData(90)]
    [InlineData(270)]
    [InlineData(180)]
    public void YanYatikVeTersFotografOkunur(int degrees)
    {
        // Yön bilgisi (EXIF) yüklemede atılır: dik çekilmiş fotoğraf yan yatık gelebilir.
        using var b = Receipt();
        using var turned = Turn(b, degrees);
        AssertReceipt(Reader.Read(Jpeg(turned), TestContext.Current.CancellationToken));
    }

    [Fact]
    public void BosFotografOkunmaz()
    {
        using var b = new SKBitmap(400, 600);
        using (var canvas = new SKCanvas(b)) canvas.Clear(SKColors.White);
        Assert.Null(Reader.Read(Jpeg(b), TestContext.Current.CancellationToken));
    }

    [Fact]
    public void OcrHatasiYuklemeyiDurdurmaz()
    {
        var reader = new DocumentReader(NullLogger<DocumentReader>.Instance, new Failing());
        using var b = Receipt();
        Assert.Null(reader.Read(Jpeg(b), TestContext.Current.CancellationToken));
    }

    [Fact]
    public void IptalEdilenIstekteOkumaYapilmaz()
    {
        // Kullanıcı bağlantıyı keserse OCR sürmez; yükleme yine durmaz.
        using var cts = new CancellationTokenSource();
        cts.Cancel();
        using var b = Receipt();
        Assert.Null(Reader.Read(Jpeg(b), cts.Token));
    }

    private sealed class Failing : ITextRecognizer
    {
        public IReadOnlyList<OcrLine> Recognize(SKBitmap bitmap, CancellationToken ct) => throw new OperationCanceledException(ct);
    }

    /// <summary>
    /// İnternetten toplanmış fiş fotoğrafları (Flutter test_data/receipts, git dışı): sunucu OCR'ı + ayrıştırıcı.
    /// İşaretsiz yanlış 0 olmalı; doğru sayıları ilk ölçümden (ML Kit: toplam 12, tarih 13).
    /// </summary>
    [Fact]
    public void VeriSetiSessizYanlisYok()
    {
        var dir = ReceiptDataset.Folder;
        Assert.SkipWhen(dir is null || !File.Exists(Path.Combine(dir, "c01.jpg")), "fiş görselleri yok (Flutter: tool/ ile indirilir)");
        var score = ReceiptDataset.Score(file =>
        {
            var data = File.ReadAllBytes(Path.Combine(dir!, file));
            return Reader.Read(new CleanFile(FileKind.Jpeg, data), TestContext.Current.CancellationToken);
        }, out var silent);
        Assert.Empty(silent);
        Assert.True(score["total"] >= 12, $"doğru toplam {score["total"]}");
        Assert.True(score["date"] >= 12, $"doğru tarih {score["date"]}");
    }
}
