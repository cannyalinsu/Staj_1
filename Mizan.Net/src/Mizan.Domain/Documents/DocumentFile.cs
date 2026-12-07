using System.Buffers.Binary;
using System.Xml;

namespace Mizan.Domain.Documents;

/// <summary>Belgeye eklenen dosyanın türü (içerikten anlaşılır, uzantıya güvenilmez).</summary>
public enum FileKind
{
    Jpeg,
    Png,
    Pdf,
    Xml,
}

/// <summary>Denetlenmiş, saklanmaya hazır dosya.</summary>
public sealed record CleanFile(FileKind Kind, byte[] Data);

/// <summary>
/// Yüklenen belge dosyası: JPEG, PNG, PDF ya da UBL-TR XML. Uzantı ile içerik aynı türü göstermeli; içerik türün
/// yapısına uymalı (yalnız ilk baytlara bakılmaz). Görüntülerin meta verisi (konum, cihaz, yorum) atılır.
/// </summary>
public static class DocumentFile
{
    public const int MaxImageBytes = JpegImage.MaxBytes;
    public const int MaxPdfBytes = 5 * 1024 * 1024;
    public const int MaxXmlBytes = 2 * 1024 * 1024;

    /// <summary>Herhangi bir türün en büyüğü (istek gövdesi sınırı için).</summary>
    public const int MaxBytes = MaxPdfBytes;

    /// <summary>Dosya seçicide gösterilen uzantılar.</summary>
    public const string Accept = ".jpg,.jpeg,.png,.pdf,.xml";

    public static string Extension(this FileKind kind) => kind switch
    {
        FileKind.Png => ".png",
        FileKind.Pdf => ".pdf",
        FileKind.Xml => ".xml",
        _ => ".jpg",
    };

    public static string ContentType(this FileKind kind) => kind switch
    {
        FileKind.Png => "image/png",
        FileKind.Pdf => "application/pdf",
        FileKind.Xml => "application/xml",
        _ => "image/jpeg",
    };

    public static bool IsImage(this FileKind kind) => kind is FileKind.Jpeg or FileKind.Png;

    public static int MaxBytesOf(FileKind kind) => kind switch
    {
        FileKind.Pdf => MaxPdfBytes,
        FileKind.Xml => MaxXmlBytes,
        _ => MaxImageBytes,
    };

    /// <summary>Dosyayı denetler; uygunsa saklanacak kopyasını döndürür.</summary>
    /// <exception cref="DomainException">Tür desteklenmiyor, dosya büyük ya da içerik türüne uymuyor.</exception>
    public static CleanFile Read(string? fileName, ReadOnlySpan<byte> data)
    {
        FileKind? kind = Path.GetExtension(fileName ?? "").ToLowerInvariant() switch
        {
            ".jpg" or ".jpeg" => FileKind.Jpeg,
            ".png" => FileKind.Png,
            ".pdf" => FileKind.Pdf,
            ".xml" => FileKind.Xml,
            _ => null,
        };
        if (kind is not { } k) throw new DomainException("Yalnız JPEG, PNG, PDF ya da XML dosyası yüklenebilir.");
        if (data.Length == 0) throw new DomainException("Dosya boş.");
        if (data.Length > MaxBytesOf(k))
            throw new DomainException($"{Name(k)} en çok {MaxBytesOf(k) / (1024 * 1024)} MB olabilir.");

        var clean = k switch
        {
            FileKind.Jpeg => JpegImage.Clean(data),
            FileKind.Png => PngImage.Clean(data),
            FileKind.Pdf => PdfFile.Check(data),
            _ => XmlFile.Check(data),
        };
        if (clean is null) throw new DomainException(k switch
        {
            FileKind.Xml => "Dosya e-Fatura ya da e-Arşiv XML'i (UBL-TR) değil ya da bozuk.",
            _ => $"Dosya geçerli bir {Name(k)} değil ya da bozuk.",
        });
        if (k == FileKind.Pdf && PdfFile.HasActiveContent(clean))
            throw new DomainException("PDF'te betik, gömülü dosya ya da form işlemi var; güvenlik için yüklenmez.");
        return new CleanFile(k, clean);
    }

    private static string Name(FileKind kind) => kind switch
    {
        FileKind.Png => "PNG",
        FileKind.Pdf => "PDF",
        FileKind.Xml => "XML",
        _ => "JPEG",
    };
}

/// <summary>
/// PNG: imza, IHDR ile başlayan, CRC'si tutan parçalar, IEND ile biten dosya; sonrasında veri yok.
/// Meta veri parçaları (metin, EXIF, zaman) atılır; görüntü verisine dokunulmaz.
/// </summary>
public static class PngImage
{
    private static ReadOnlySpan<byte> Signature => [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

    /// <summary>
    /// Saklanan isteğe bağlı parçalar: yalnız görüntünün çizimi için gerekenler. Geri kalanı (metin, EXIF, zaman,
    /// ICC profili, özel ya da bilinmeyen parçalar) kişisel veri taşıyabilir; atılır.
    /// </summary>
    private static readonly HashSet<string> Kept = new(StringComparer.Ordinal) { "tRNS", "gAMA", "cHRM", "sRGB", "pHYs", "sBIT", "bKGD" };

    /// <summary>Çözücülerin bildiği zorunlu parçalar; bilinmeyen zorunlu parça reddedilir.</summary>
    private static readonly HashSet<string> Critical = new(StringComparer.Ordinal) { "IHDR", "PLTE", "IDAT", "IEND" };

    private static readonly uint[] CrcTable = BuildCrcTable();

    public static byte[]? Clean(ReadOnlySpan<byte> data)
    {
        if (data.Length < Signature.Length + 12 || data.Length > JpegImage.MaxBytes || !data.StartsWith(Signature)) return null;
        using var output = new MemoryStream(data.Length);
        output.Write(Signature);
        var i = Signature.Length;
        var first = true;
        var sawData = false;
        while (true)
        {
            if (i + 12 > data.Length) return null;
            var length = BinaryPrimitives.ReadUInt32BigEndian(data[i..]);
            if (length > (uint)(data.Length - i - 12)) return null;
            var size = (int)length;
            var type = data.Slice(i + 4, 4);
            foreach (var c in type)
                if (c is not ((>= (byte)'A' and <= (byte)'Z') or (>= (byte)'a' and <= (byte)'z'))) return null;
            var end = i + 12 + size;
            if (Crc(data.Slice(i + 4, 4 + size)) != BinaryPrimitives.ReadUInt32BigEndian(data[(end - 4)..])) return null;

            var name = System.Text.Encoding.ASCII.GetString(type);
            if (first)
            {
                if (name != "IHDR" || size != 13) return null;
                var width = BinaryPrimitives.ReadUInt32BigEndian(data[(i + 8)..]);
                var height = BinaryPrimitives.ReadUInt32BigEndian(data[(i + 12)..]);
                if (width is 0 or > JpegImage.MaxSide || height is 0 or > JpegImage.MaxSide) return null;
                first = false;
            }
            else if (name == "IHDR") return null;
            if (char.IsUpper(name[0]) && !Critical.Contains(name)) return null;
            if (name == "IDAT") sawData = true;
            if (name == "IEND")
            {
                if (!sawData || end != data.Length) return null;
                output.Write(data[i..end]);
                return output.ToArray();
            }
            if (Critical.Contains(name) || Kept.Contains(name)) output.Write(data[i..end]);
            i = end;
        }
    }

    private static uint Crc(ReadOnlySpan<byte> bytes)
    {
        var crc = 0xFFFFFFFFu;
        foreach (var b in bytes) crc = CrcTable[(crc ^ b) & 0xFF] ^ (crc >> 8);
        return crc ^ 0xFFFFFFFFu;
    }

    private static uint[] BuildCrcTable()
    {
        var table = new uint[256];
        for (var n = 0u; n < 256; n++)
        {
            var c = n;
            for (var k = 0; k < 8; k++) c = (c & 1) != 0 ? 0xEDB88320u ^ (c >> 1) : c >> 1;
            table[n] = c;
        }
        return table;
    }
}

/// <summary>PDF: "%PDF-x.y" ile başlar, son 1 KB içinde "%%EOF" vardır.</summary>
public static class PdfFile
{
    /// <summary>Açıldığında kod çalıştıran ya da dosya taşıyan PDF adları.</summary>
    private static readonly HashSet<string> Active = new(StringComparer.Ordinal)
    {
        "JavaScript", "JS", "Launch", "EmbeddedFile", "EmbeddedFiles", "RichMedia", "XFA", "SubmitForm", "ImportData", "GoToE",
        "GoToR", "AA",
    };

    /// <summary>Açılan akışların toplam en büyük boyutu (sıkıştırma bombasına karşı); aşılırsa dosya reddedilir.</summary>
    public const int MaxInflatedBytes = 32 * 1024 * 1024;

    public static byte[]? Check(ReadOnlySpan<byte> data)
    {
        if (data.Length < 16 || data.Length > DocumentFile.MaxPdfBytes) return null;
        if (!data.StartsWith("%PDF-"u8) || !char.IsAsciiDigit((char)data[5]) || data[6] != (byte)'.' || !char.IsAsciiDigit((char)data[7]))
            return null;
        var tail = data[Math.Max(0, data.Length - 1024)..];
        return tail.IndexOf("%%EOF"u8) < 0 ? null : data.ToArray();
    }

    /// <summary>
    /// Betik, başlatma, otomatik işlem, gömülü dosya ya da form gönderimi adı var mı (#xx kaçışları çözülerek).
    /// Zlib ile sıkıştırılmış akışlar (nesne akışları dahil) açılıp onlar da taranır; açılan toplam boyut
    /// <see cref="MaxInflatedBytes"/>'ı aşarsa dosya etkin içerikli sayılır. Bağlantı (URI) serbesttir: faturalarda olur.
    /// Ek önlemdir; asıl koruma dosyanın sitede açılmaması, indirilmesidir.
    /// </summary>
    public static bool HasActiveContent(ReadOnlySpan<byte> data)
    {
        if (HasActiveName(data)) return true;
        var budget = MaxInflatedBytes;
        var i = 0;
        while (true)
        {
            var start = data[i..].IndexOf("stream"u8);
            if (start < 0) return false;
            start += i + 6;
            if (start > 6 && data[start - 7] == (byte)'d') { i = start; continue; }   // "endstream"
            if (start < data.Length && data[start] == 0x0D) start++;   // CR
            if (start < data.Length && data[start] == 0x0A) start++;   // LF
            var length = data[start..].IndexOf("endstream"u8);
            if (length < 0) return false;
            var body = data.Slice(start, length);
            if (body.Length > 2 && IsZlib(body[0], body[1]))
            {
                var inflated = Inflate(body, ref budget);
                if (inflated is null || HasActiveName(inflated)) return true;
            }
            i = start + length + 9;
        }
    }

    /// <summary>Zlib akışını açar; bütçe biterse null (bozuk akış boş sayılır: okuyucular da açamaz).</summary>
    private static byte[]? Inflate(ReadOnlySpan<byte> body, ref int budget)
    {
        using var input = new MemoryStream(body.ToArray(), writable: false);
        using var zlib = new System.IO.Compression.ZLibStream(input, System.IO.Compression.CompressionMode.Decompress);
        using var output = new MemoryStream();
        var buffer = new byte[16 * 1024];
        try
        {
            int read;
            while ((read = zlib.Read(buffer)) > 0)
            {
                budget -= read;
                if (budget < 0) return null;
                output.Write(buffer, 0, read);
            }
        }
        catch (InvalidDataException)
        {
            // Yarım ya da bozuk akış: okunabildiği kadarı taranır.
        }
        return output.ToArray();
    }

    /// <summary>Geçerli zlib başlığı: yöntem 8 (deflate), pencere ≤ 32 KB, başlık 31'e bölünür (yalnız 0x78 değil).</summary>
    private static bool IsZlib(byte cmf, byte flg) => (cmf & 0x0F) == 8 && cmf >> 4 <= 7 && ((cmf << 8) | flg) % 31 == 0;

    private static bool HasActiveName(ReadOnlySpan<byte> data)
    {
        var name = new System.Text.StringBuilder();
        for (var i = 0; i < data.Length; i++)
        {
            if (data[i] != (byte)'/') continue;
            name.Clear();
            var j = i + 1;
            while (j < data.Length && !IsDelimiter(data[j]) && name.Length < 64)
            {
                if (data[j] == (byte)'#' && j + 2 < data.Length && IsHex(data[j + 1]) && IsHex(data[j + 2]))
                {
                    name.Append((char)Convert.ToByte(System.Text.Encoding.ASCII.GetString(data.Slice(j + 1, 2)), 16));
                    j += 3;
                }
                else name.Append((char)data[j++]);
            }
            if (Active.Contains(name.ToString())) return true;
            i = j - 1;
        }
        return false;
    }

    private static bool IsDelimiter(byte b) =>
        b is (byte)' ' or (byte)'\t' or (byte)'\r' or (byte)'\n' or (byte)'\f' or 0
            or (byte)'(' or (byte)')' or (byte)'<' or (byte)'>' or (byte)'[' or (byte)']' or (byte)'{' or (byte)'}' or (byte)'/' or (byte)'%';

    private static bool IsHex(byte b) => char.IsAsciiHexDigit((char)b);
}

/// <summary>UBL-TR fatura XML'i (e-Fatura, e-Arşiv): iyi biçimli, kök öğe UBL Invoice. DTD ve dış kaynak yasak.</summary>
public static class XmlFile
{
    public const string UblInvoiceNamespace = "urn:oasis:names:specification:ubl:schema:xsd:Invoice-2";

    /// <summary>En derin öğe düzeyi. İmzalı UBL-TR 20'yi geçmez; çok derin XML okunurken yığını taşırır (süreç çöker).</summary>
    public const int MaxDepth = 64;

    /// <summary>XXE ve "milyar gülüş" saldırılarına kapalı okuyucu ayarları (UBL okuyucusu da bunu kullanır).</summary>
    public static XmlReaderSettings SafeSettings(int maxBytes) => new()
    {
        DtdProcessing = DtdProcessing.Prohibit,
        XmlResolver = null,
        MaxCharactersInDocument = maxBytes,
        MaxCharactersFromEntities = 0,
        IgnoreComments = true,
        IgnoreProcessingInstructions = true,
    };

    public static byte[]? Check(ReadOnlySpan<byte> data)
    {
        if (data.Length > DocumentFile.MaxXmlBytes) return null;
        var copy = data.ToArray();
        try
        {
            using var stream = new MemoryStream(copy, writable: false);
            using var reader = XmlReader.Create(stream, SafeSettings(DocumentFile.MaxXmlBytes));
            if (reader.MoveToContent() != XmlNodeType.Element || reader.LocalName != "Invoice" || reader.NamespaceURI != UblInvoiceNamespace)
                return null;
            while (reader.Read())
            {
                // Sonuna kadar okunur: iyi biçimli olmayan ya da çok derin dosya reddedilir.
                if (reader.Depth > MaxDepth) return null;
            }
            return copy;
        }
        catch (XmlException)
        {
            return null;
        }
    }
}
