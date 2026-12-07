namespace Mizan.Domain.Documents;

/// <summary>
/// Yüklenen fiş görüntüsü: yalnız JPEG. Saklamadan önce meta veri (EXIF: konum, cihaz; yorumlar) atılır;
/// görüntü verisine dokunulmaz. Bölüm yapısı baştan sona okunur: bitiş işaretinden (EOI) sonra veri
/// (eklenmiş HTML/ZIP, ikinci görüntü) kabul edilmez, taramalar arasındaki meta veri de atılır.
/// </summary>
public static class JpegImage
{
    /// <summary>Sıkıştırılmış fiş görüntüsü telefonda ~700 KB altına iner; pay bırakıldı.</summary>
    public const int MaxBytes = 2 * 1024 * 1024;

    /// <summary>En büyük kenar (piksel): açan tarayıcı ya da telefon devasa bir görüntüyle yorulmasın.</summary>
    public const int MaxSide = 10_000;

    /// <summary>
    /// Geçerli JPEG ise APP1..APP15 (EXIF, XMP, üretici verisi) ve COM bölümlerinin atıldığı kopyayı,
    /// değilse null döndürür. APP0 (JFIF) kalır.
    /// </summary>
    public static byte[]? Clean(ReadOnlySpan<byte> data)
    {
        if (data.Length < 4 || data.Length > MaxBytes || data[0] != 0xFF || data[1] != 0xD8) return null;
        using var output = new MemoryStream(data.Length);
        output.Write(data[..2]);
        var i = 2;
        bool frame = false, scanned = false, inScan = false;
        while (true)
        {
            if (inScan)
            {
                // Sıkıştırılmış veri: FF 00 (kaçış) ve FF D0..D7 (RST) verinin parçası; başka FF xx bölüm başı.
                var start = i;
                while (true)
                {
                    if (i + 1 >= data.Length) return null;
                    if (data[i] == 0xFF && data[i + 1] != 0x00 && data[i + 1] is not (>= 0xD0 and <= 0xD7)) break;
                    i += data[i] == 0xFF ? 2 : 1;
                }
                output.Write(data[start..i]);
                inScan = false;
            }
            if (i + 2 > data.Length || data[i] != 0xFF) return null;
            var marker = data[i + 1];
            if (marker == 0xFF) { i++; continue; }          // dolgu baytı
            if (marker == 0xD9)                               // EOI: dosyanın sonu olmalı
            {
                if (!scanned || i + 2 != data.Length) return null;
                output.Write(data[i..]);
                return output.ToArray();
            }
            if (i + 4 > data.Length) return null;
            var length = (data[i + 2] << 8) | data[i + 3];    // uzunluk, kendi 2 baytı dahil
            if (length < 2 || i + 2 + length > data.Length) return null;
            if (marker is >= 0xC0 and <= 0xCF and not 0xC4 and not 0xC8 and not 0xCC)   // SOFn: boyutlar
            {
                if (length < 8) return null;
                var height = (data[i + 5] << 8) | data[i + 6];
                var width = (data[i + 7] << 8) | data[i + 8];
                if (height is 0 or > MaxSide || width is 0 or > MaxSide) return null;
                frame = true;
            }
            if (marker == 0xDA)                               // SOS: ardından görüntü verisi
            {
                if (!frame) return null;
                scanned = inScan = true;
            }
            var drop = marker is >= 0xE1 and <= 0xEF || marker == 0xFE;
            if (!drop) output.Write(data.Slice(i, 2 + length));
            i += 2 + length;
        }
    }
}
