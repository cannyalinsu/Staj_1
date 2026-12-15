using System.Buffers.Binary;
using System.IO.Compression;

namespace Mizan.Domain.Documents;

/// <summary>Toplu yüklemeden çıkan tek XML: içeriği ya da neden alınmadığı.</summary>
/// <param name="Name">Gösterilecek ad (zip içindeyse "arşiv.zip / fatura.xml"); diske yazılmaz.</param>
public sealed record BatchItem(string Name, byte[]? Data, string? Error);

/// <summary>
/// Toplu e-Fatura yüklemesi: XML dosyaları ve içinde XML olan zip arşivleri (GİB portalı ve entegratör indirmeleri).
/// Zip girdileri belleğe tek tek, açılmış boyut sınırıyla okunur (bildirilen boyuta güvenilmez); girdi adı yalnız
/// gösterilir, dosya sistemine dokunmaz. Zip içindeki zip açılmaz. Sınırlar tüm yükleme için ortaktır.
/// </summary>
public sealed class InvoiceBatch
{
    /// <summary>Bir yüklemede en çok fatura (XML).</summary>
    public const int MaxInvoices = 500;

    /// <summary>Bir yüklemede en çok seçilen dosya (XML ya da zip).</summary>
    public const int MaxFiles = MaxInvoices;

    /// <summary>Bir zip'te en çok girdi (klasör ve XML olmayanlar dahil).</summary>
    public const int MaxArchiveEntries = 2_000;

    /// <summary>İstek gövdesi sınırı (tüm dosyalar).</summary>
    public const long MaxRequestBytes = 32 * 1024 * 1024;

    /// <summary>Açılan XML'lerin toplam en büyük boyutu (sıkıştırma bombasına karşı).</summary>
    public const long MaxExpandedBytes = 256L * 1024 * 1024;

    private const int NameMax = 120;

    private static readonly System.Globalization.CultureInfo Tr = System.Globalization.CultureInfo.GetCultureInfo("tr-TR");

    private int invoices;
    private long expanded;

    /// <summary>XML olmayan (atlanan) dosya ya da zip girdisi sayısı.</summary>
    public int Skipped { get; private set; }

    /// <summary>Fatura ya da boyut sınırına gelindi; kalan dosyalar okunmadı.</summary>
    public bool Truncated { get; private set; }

    /// <summary>Dosyayı açar: XML ise kendisi, zip ise içindeki XML'ler. Sınıra gelinince durur (<see cref="Truncated"/>).</summary>
    public IEnumerable<BatchItem> Expand(string? fileName, Stream data, CancellationToken ct = default)
    {
        ArgumentNullException.ThrowIfNull(data);
        var name = Shorten(Path.GetFileName((fileName ?? "").Replace('\\', '/')));
        var ext = Path.GetExtension(name).ToLowerInvariant();
        if (ext == ".xml") return Xml(name, data, ct);
        if (ext == ".zip") return Zip(name, data, ct);
        Skipped++;
        return [];
    }

    private IEnumerable<BatchItem> Xml(string name, Stream data, CancellationToken ct)
    {
        if (!Take()) yield break;
        yield return Read(name, data, ct);
    }

    private IEnumerable<BatchItem> Zip(string name, Stream data, CancellationToken ct)
    {
        // ZipArchive merkez dizinin tamamını nesneye çevirir: girdi sayısı önce akıştan, belleğe almadan sayılır.
        var count = CountEntries(data, MaxArchiveEntries);
        if (count is null)
        {
            yield return new BatchItem(name, null, "Zip dosyası bozuk ya da okunamıyor.");
            yield break;
        }
        if (count > MaxArchiveEntries)
        {
            yield return TooManyEntries(name);
            yield break;
        }
        data.Position = 0;
        var zip = OpenZip(data);
        if (zip is null)
        {
            yield return new BatchItem(name, null, "Zip dosyası bozuk ya da okunamıyor.");
            yield break;
        }
        using (zip)
        {
            var entries = zip.Entries;
            if (entries.Count > MaxArchiveEntries)
            {
                yield return TooManyEntries(name);
                yield break;
            }
            foreach (var entry in entries)
            {
                ct.ThrowIfCancellationRequested();
                if (entry.FullName.EndsWith('/') || entry.FullName.EndsWith('\\')) continue;   // klasör
                var entryName = Path.GetFileName(entry.FullName.Replace('\\', '/'));
                if (!entryName.EndsWith(".xml", StringComparison.OrdinalIgnoreCase))
                {
                    Skipped++;
                    continue;
                }
                if (!Take()) yield break;
                var shown = Shorten($"{name} / {entryName}");
                if (entry.Length > DocumentFile.MaxXmlBytes)
                {
                    yield return TooLarge(shown);
                    continue;
                }
                BatchItem item;
                try
                {
                    using var stream = entry.Open();
                    item = Read(shown, stream, ct);
                }
                catch (Exception e) when (e is InvalidDataException or NotSupportedException or IOException)
                {
                    // Şifreli, desteklenmeyen sıkıştırma ya da bozuk girdi.
                    item = new BatchItem(shown, null, "Zip içindeki dosya açılamadı (şifreli ya da bozuk).");
                }
                yield return item;
                if (Truncated) yield break;
            }
        }
    }

    private static BatchItem TooManyEntries(string name) =>
        new(name, null, string.Create(Tr, $"Zip'te {MaxArchiveEntries:N0}'den çok dosya var; daha küçük parçalara bölün."));

    private const uint EndSignature = 0x06054b50;
    private const uint Zip64LocatorSignature = 0x07064b50;
    private const uint Zip64EndSignature = 0x06064b50;
    private const uint DirectorySignature = 0x02014b50;

    /// <summary>
    /// Merkez dizindeki kayıt sayısı, ZipArchive'in okuyacağı gibi: dizin sonu kaydı sondan geriye aranır (Zip64 dahil),
    /// dizin başından imza tuttuğu sürece kayıtlar sayılır; yalnız 46 baytlık başlıklar okunur. Bildirilen sayıya
    /// güvenilmez. Okunamazsa null; <paramref name="max"/> aşılınca sayma durur (max + 1).
    /// </summary>
    public static int? CountEntries(Stream s, int max)
    {
        if (!s.CanSeek || s.Length < 22) return null;
        try
        {
            var tail = new byte[(int)Math.Min(s.Length, 20 + 22 + ushort.MaxValue)];   // Zip64 bulucu + dizin sonu + yorum
            s.Position = s.Length - tail.Length;
            s.ReadExactly(tail);
            var end = -1;
            for (var i = tail.Length - 22; i >= 0; i--)
            {
                if (U32(tail, i) == EndSignature)
                {
                    end = i;
                    break;
                }
            }
            if (end < 0) return null;

            long start = U32(tail, end + 16);
            if (U16(tail, end + 4) == ushort.MaxValue || U16(tail, end + 10) == ushort.MaxValue || start == uint.MaxValue)
            {
                if (end >= 20 && U32(tail, end - 20) == Zip64LocatorSignature)
                {
                    var record = (long)BinaryPrimitives.ReadUInt64LittleEndian(tail.AsSpan(end - 20 + 8));
                    if (record < 0 || record > s.Length - 56) return null;
                    var zip64 = new byte[56];
                    s.Position = record;
                    s.ReadExactly(zip64);
                    if (U32(zip64, 0) != Zip64EndSignature) return null;
                    start = (long)BinaryPrimitives.ReadUInt64LittleEndian(zip64.AsSpan(48));
                }
            }
            if (start < 0 || start > s.Length) return null;

            var header = new byte[46];
            var count = 0;
            for (var pos = start; pos <= s.Length - header.Length;)
            {
                s.Position = pos;
                s.ReadExactly(header);
                if (U32(header, 0) != DirectorySignature) break;
                if (++count > max) break;
                pos += header.Length + U16(header, 28) + U16(header, 30) + U16(header, 32);
            }
            return count;
        }
        catch (EndOfStreamException)
        {
            return null;
        }

        static uint U32(byte[] b, int at) => BinaryPrimitives.ReadUInt32LittleEndian(b.AsSpan(at));
        static ushort U16(byte[] b, int at) => BinaryPrimitives.ReadUInt16LittleEndian(b.AsSpan(at));
    }

    /// <summary>Zip'i açar (merkez dizini okunur); bozuksa null.</summary>
    private static ZipArchive? OpenZip(Stream data)
    {
        try
        {
            return new ZipArchive(data, ZipArchiveMode.Read, leaveOpen: true);
        }
        catch (InvalidDataException)
        {
            return null;
        }
    }

    /// <summary>Sıradaki faturaya yer var mı; yoksa yükleme kesilir.</summary>
    private bool Take()
    {
        if (Truncated) return false;
        if (invoices >= MaxInvoices)
        {
            Truncated = true;
            return false;
        }
        invoices++;
        return true;
    }

    /// <summary>En çok <see cref="DocumentFile.MaxXmlBytes"/> okur; fazlası ya da toplam bütçe aşılırsa okumaz.</summary>
    private BatchItem Read(string name, Stream stream, CancellationToken ct)
    {
        using var buffer = new MemoryStream();
        var chunk = new byte[16 * 1024];
        int read;
        while ((read = stream.Read(chunk)) > 0)
        {
            ct.ThrowIfCancellationRequested();
            expanded += read;
            if (expanded > MaxExpandedBytes)
            {
                Truncated = true;
                return new BatchItem(name, null, "Dosyalar açıldığında toplam boyut sınırı aşıldı; kalanlar yüklenmedi.");
            }
            if (buffer.Length + read > DocumentFile.MaxXmlBytes) return TooLarge(name);
            buffer.Write(chunk, 0, read);
        }
        return buffer.Length == 0 ? new BatchItem(name, null, "Dosya boş.") : new BatchItem(name, buffer.ToArray(), null);
    }

    private static BatchItem TooLarge(string name) =>
        new(name, null, $"XML en çok {DocumentFile.MaxXmlBytes / (1024 * 1024)} MB olabilir.");

    /// <summary>Gösterilecek ad: denetim karakteri atılır, uzunsa sonu kalır (dosya adı sondadır).</summary>
    private static string Shorten(string name)
    {
        var clean = new string([.. name.Where(c => !char.IsControl(c))]);
        if (clean.Length == 0) return "(adsız)";
        return clean.Length <= NameMax ? clean : "…" + clean[^(NameMax - 1)..];
    }
}
