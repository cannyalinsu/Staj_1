using Microsoft.Extensions.Configuration;
using Mizan.Domain.Documents;

namespace Mizan.Infrastructure.Documents;

/// <summary>Belge dosyalarının (görüntü, PDF, XML) saklandığı yer. Dosyalara yalnız yetki denetleyen uçlardan erişilir.</summary>
public interface IDocumentImages
{
    Task SaveAsync(Guid companyId, Guid documentId, Guid imageId, FileKind kind, byte[] data, CancellationToken ct);
    Task<byte[]?> ReadAsync(Guid companyId, Guid documentId, Guid imageId, FileKind kind, CancellationToken ct);
    void Delete(Guid companyId, Guid documentId, Guid imageId, FileKind kind);
}

/// <summary>
/// Diskte: {kök}/{firma}/{belge}_{dosya}.{jpg|png|pdf|xml}. Kök <c>Dosyalar:Klasor</c> ayarı (API ve web aynı klasörü görmeli);
/// verilmezse kullanıcının yerel uygulama verisi altında. Adlar yalnız GUID'den oluşur (yol enjeksiyonu yok);
/// yazma önce geçici dosyaya, sonra taşıma (yarım dosya kalmaz; hata olursa geçici dosya silinir).
/// </summary>
public sealed class DiskDocumentImages(IConfiguration configuration) : IDocumentImages
{
    private readonly string _root = configuration["Dosyalar:Klasor"] is { Length: > 0 } root
        ? root
        : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Mizan", "belgeler");

    public async Task SaveAsync(Guid companyId, Guid documentId, Guid imageId, FileKind kind, byte[] data, CancellationToken ct)
    {
        var path = PathOf(companyId, documentId, imageId, kind);
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        var temp = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            await File.WriteAllBytesAsync(temp, data, ct).ConfigureAwait(false);
            File.Move(temp, path, overwrite: true);
        }
        finally
        {
            File.Delete(temp);   // taşındıysa yok; yarım kaldıysa fiş içeriği diskte kalmasın
        }
    }

    public async Task<byte[]?> ReadAsync(Guid companyId, Guid documentId, Guid imageId, FileKind kind, CancellationToken ct)
    {
        var path = PathOf(companyId, documentId, imageId, kind);
        return File.Exists(path) ? await File.ReadAllBytesAsync(path, ct).ConfigureAwait(false) : null;
    }

    public void Delete(Guid companyId, Guid documentId, Guid imageId, FileKind kind) => File.Delete(PathOf(companyId, documentId, imageId, kind));

    private string PathOf(Guid companyId, Guid documentId, Guid imageId, FileKind kind) =>
        Path.Combine(_root, companyId.ToString("N"), documentId.ToString("N") + "_" + imageId.ToString("N") + kind.Extension());
}
