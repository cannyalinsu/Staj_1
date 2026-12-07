using System.Collections.Concurrent;
using Mizan.Infrastructure.Documents;

namespace Mizan.Infrastructure.Tests;

internal sealed class MemoryImages : IDocumentImages
{
    public ConcurrentDictionary<(Guid Company, Guid Document, Guid Image), byte[]> Files { get; } = new();

    /// <summary>Dosya yazıldıktan sonra, kayıttan önce çalışır (eşzamanlı değişikliği taklit etmek için).</summary>
    public Func<Task>? AfterSave { get; set; }

    public async Task SaveAsync(Guid companyId, Guid documentId, Guid imageId, byte[] jpeg, CancellationToken ct)
    {
        Files[(companyId, documentId, imageId)] = jpeg;
        if (AfterSave is { } after) await after();
    }

    public Task<byte[]?> ReadAsync(Guid companyId, Guid documentId, Guid imageId, CancellationToken ct) =>
        Task.FromResult(Files.TryGetValue((companyId, documentId, imageId), out var data) ? data : null);

    public void Delete(Guid companyId, Guid documentId, Guid imageId) => Files.TryRemove((companyId, documentId, imageId), out _);
}
