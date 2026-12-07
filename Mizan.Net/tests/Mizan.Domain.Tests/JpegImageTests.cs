using Mizan.Domain.Documents;
using Mizan.Tests.Shared;

namespace Mizan.Domain.Tests;

// Yüklenen görüntüden konum/cihaz bilgisi (EXIF) ve yorumlar atılır; görüntü verisi aynı kalır.
public class JpegImageTests
{
    private static byte[] Jpeg(bool withMetadata = true) => TestJpeg.Make(withMetadata);

    [Fact]
    public void ExifVeYorumAtilirGoruntuVerisiKalir()
    {
        var clean = JpegImage.Clean(Jpeg());

        Assert.Equal(Jpeg(withMetadata: false), clean);
        Assert.DoesNotContain("GPS", System.Text.Encoding.ASCII.GetString(clean!), StringComparison.Ordinal);
    }

    [Fact]
    public void TaramalarArasindakiMetaVeriDeAtilir()
    {
        var clean = JpegImage.Clean(TestJpeg.Progressive());

        Assert.Equal(TestJpeg.Progressive(withMetadata: false), clean);
    }

    [Fact]
    public void TemizGoruntuAynenKalir() => Assert.Equal(Jpeg(false), JpegImage.Clean(Jpeg(false)));

    [Fact]
    public void JpegOlmayanBozukYaDaBuyukReddedilir()
    {
        Assert.Null(JpegImage.Clean([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]));      // PNG
        Assert.Null(JpegImage.Clean("<svg onload=alert(1)>"u8));
        Assert.Null(JpegImage.Clean(Jpeg().AsSpan(..^2)));                                          // sonu yok
        Assert.Null(JpegImage.Clean(Jpeg().AsSpan(..20)));                                          // yarım bölüm
        Assert.Null(JpegImage.Clean([0xFF, 0xD8, 0xFF, 0xE1, 0x00, 0x01]));                   // geçersiz uzunluk
        Assert.Null(JpegImage.Clean([.. Jpeg(), .. "<html><script>alert(1)</script>"u8.ToArray(), 0xFF, 0xD9]));   // EOI'den sonra veri
        Assert.Null(JpegImage.Clean([.. Jpeg(), 0xFF, 0xD8, 0xFF, 0xD9]));                          // ikinci görüntü
        byte[] noFrame = [0xFF, 0xD8, 0xFF, 0xDA, 0x00, 0x02, 0x12, 0xFF, 0xD9];
        Assert.Null(JpegImage.Clean(noFrame));                                                      // boyutsuz tarama
        byte[] huge = [.. Jpeg()];
        TestJpeg.Frame(height: JpegImage.MaxSide + 1).CopyTo(huge.AsSpan(huge.AsSpan().IndexOf(TestJpeg.Frame())));
        Assert.Null(JpegImage.Clean(huge));                                                         // dev boyut
        byte[] big = [.. Jpeg()[..^2], .. new byte[JpegImage.MaxBytes], 0xFF, 0xD9];
        Assert.Null(JpegImage.Clean(big));
    }
}
