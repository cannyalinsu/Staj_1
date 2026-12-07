using System.IO.Compression;
using UglyToad.PdfPig.Filters;
using UglyToad.PdfPig.Tokens;

namespace Mizan.Infrastructure.Documents;

/// <summary>
/// PdfPig'in akış çözücülerine sınır: yalnız tek katman Flate (ve çözülmeden geçen görüntü kodlamaları) açılır,
/// açılan toplam boyut <see cref="MaxBytes"/>'ı geçemez. Çift Flate, LZW, RunLength gibi zincirler küçük bir
/// dosyadan gigabaytlarca veri üretebilir (sıkıştırma bombası): böyle PDF okunmaz, elle girilir.
/// Her PDF için yeni örnek (bütçe belge başınadır).
/// </summary>
internal sealed class PdfFilterBudget(int maxBytes = PdfFilterBudget.MaxBytes) : IFilterProvider
{
    public const int MaxBytes = 64 * 1024 * 1024;

    private readonly IFilterProvider _inner = DefaultFilterProvider.Instance;
    private int _left = maxBytes;

    public IReadOnlyList<IFilter> GetFilters(DictionaryToken dictionary) => Guard(_inner.GetFilters(dictionary));

    public IReadOnlyList<IFilter> GetNamedFilters(IReadOnlyList<NameToken> names) => Guard(_inner.GetNamedFilters(names));

    public IReadOnlyList<IFilter> GetAllFilters() => _inner.GetAllFilters();

    private IReadOnlyList<IFilter> Guard(IReadOnlyList<IFilter> filters)
    {
        if (filters.Count == 0) return filters;
        if (filters.Count > 1) throw new PdfLimitException("Birden çok katmanlı sıkıştırma.");
        return filters[0] switch
        {
            FlateFilter flate => [new Counted(flate, this)],
            // PdfPig bunları çözmez (IsSupported false), ham veri olduğu gibi kalır.
            DctDecodeFilter or JpxDecodeFilter or Jbig2DecodeFilter or CcittFaxDecodeFilter => filters,
            var other => throw new PdfLimitException($"Desteklenmeyen sıkıştırma: {other.GetType().Name}."),
        };
    }

    /// <summary>Önce açılacak boyutu ölçer (bellek ayırmadan, bütçe kadar); sığarsa asıl çözücüye verir.</summary>
    private sealed class Counted(FlateFilter inner, PdfFilterBudget owner) : IFilter
    {
        public bool IsSupported => inner.IsSupported;

        public Memory<byte> Decode(Memory<byte> input, DictionaryToken streamDictionary, IFilterProvider filterProvider, int filterIndex)
        {
            owner._left -= InflatedSize(input, owner._left);
            return inner.Decode(input, streamDictionary, filterProvider, filterIndex);
        }
    }

    /// <summary>Zlib (ya da başlığı atlanmış ham deflate) akışının açık boyutu; sınırı aşarsa hata.</summary>
    internal static int InflatedSize(ReadOnlyMemory<byte> input, int limit)
    {
        if (input.IsEmpty) return 0;
        var size = Count(input, zlib: true, limit);
        if (size < 0 && input.Length > 2) size = Count(input[2..], zlib: false, limit);
        // Hiçbir biçimde açılamayan akış asıl çözücüye de verilmez (ölçülemeyen akış bomba olabilir).
        return size >= 0 ? size : throw new PdfLimitException("Açılamayan sıkıştırılmış akış.");
    }

    private static int Count(ReadOnlyMemory<byte> data, bool zlib, int limit)
    {
        using var source = new MemoryStream(data.ToArray(), writable: false);
        using Stream z = zlib ? new ZLibStream(source, CompressionMode.Decompress) : new DeflateStream(source, CompressionMode.Decompress);
        var buffer = new byte[16 * 1024];
        var total = 0;
        try
        {
            int read;
            while ((read = z.Read(buffer)) > 0)
            {
                total += read;
                if (total > limit) throw new PdfLimitException("Açılan veri sınırı aşıldı.");
            }
        }
        catch (InvalidDataException)
        {
            // Bozuk ya da yarım akış: açılabilen kadarı sayılır; hiç açılmadıysa öbür biçim denenir.
            return total == 0 ? -1 : total;
        }
        return total;
    }
}

/// <summary>PDF okuma sınırı aşıldı; dosya okunmaz (yükleme sürer, elle girilir).</summary>
public sealed class PdfLimitException : Exception
{
    public PdfLimitException() : base("PDF okuma sınırı aşıldı.") { }

    public PdfLimitException(string message) : base(message) { }

    public PdfLimitException(string message, Exception inner) : base(message, inner) { }
}
