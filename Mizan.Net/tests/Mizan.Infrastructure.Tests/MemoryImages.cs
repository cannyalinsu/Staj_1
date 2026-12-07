using System.Collections.Concurrent;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Documents;

namespace Mizan.Infrastructure.Tests;

internal sealed class MemoryImages : IDocumentImages
{
    public ConcurrentDictionary<(Guid Company, Guid Document, Guid Image), byte[]> Files { get; } = new();

    /// <summary>Dosya yazıldıktan sonra, kayıttan önce çalışır (eşzamanlı değişikliği taklit etmek için).</summary>
    public Func<Task>? AfterSave { get; set; }

    public async Task SaveAsync(Guid companyId, Guid documentId, Guid imageId, FileKind kind, byte[] data, CancellationToken ct)
    {
        Files[(companyId, documentId, imageId)] = data;
        if (AfterSave is { } after) await after();
    }

    public Task<byte[]?> ReadAsync(Guid companyId, Guid documentId, Guid imageId, FileKind kind, CancellationToken ct) =>
        Task.FromResult(Files.TryGetValue((companyId, documentId, imageId), out var data) ? data : null);

    public void Delete(Guid companyId, Guid documentId, Guid imageId, FileKind kind) => Files.TryRemove((companyId, documentId, imageId), out _);
}
