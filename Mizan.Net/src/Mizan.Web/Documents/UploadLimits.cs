using Mizan.Domain.Documents;

namespace Mizan.Web.Documents;

/// <summary>Web'den belge dosyası yükleme sınırları.</summary>
public static class UploadLimits
{
    /// <summary>En büyük dosya (PDF 5 MB) ve form alanları için pay.</summary>
    public const long RequestBytes = DocumentFile.MaxBytes + 64 * 1024;

    /// <summary>Kullanıcı başına yükleme sıklığı (diski doldurma ve deneme yanılmaya karşı).</summary>
    public const string RateLimitPolicy = "belge-yukleme";

    /// <summary>Toplu e-Fatura yüklemesinin istek sınırı (tüm dosyalar ve form alanları).</summary>
    public const long BulkRequestBytes = InvoiceBatch.MaxRequestBytes + 64 * 1024;

    /// <summary>Toplu yükleme sıklığı: kullanıcı başına dakikada birkaç (her biri yüzlerce belge yazar).</summary>
    public const string BulkRateLimitPolicy = "toplu-yukleme";

    /// <summary>Dosyayı belleğe okur; boyut çağıran tarafından <see cref="DocumentFile.MaxBytes"/> ile sınırlanmış olmalı.</summary>
    public static async Task<byte[]> ReadAsync(IFormFile file, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(file);
        if (file.Length > DocumentFile.MaxBytes) throw new Mizan.Domain.DomainException("Dosya çok büyük.");
        var stream = file.OpenReadStream();
        await using (stream.ConfigureAwait(false))
        {
            using var buffer = new MemoryStream((int)file.Length);
            await stream.CopyToAsync(buffer, ct).ConfigureAwait(false);
            return buffer.ToArray();
        }
    }
}
