using Mizan.Infrastructure.Banking;

namespace Mizan.Web.Books;

/// <summary>
/// Banka hareketleri listesinin formu: her satırda seçim, sürüm ve karşı hesap. En çok
/// <see cref="BankService.PageSize"/> satır (Blazor form eşlemesinin koleksiyon sınırı 100).
/// </summary>
public sealed class BankLinesForm
{
    /// <summary>"isle" (fişe dönüştür), "yoksay" ya da "geri" (yoksayılanı bekleyene al).</summary>
    public string? Action { get; set; }

    public List<LineInput> Lines { get; set; } = [];

    public sealed class LineInput
    {
        public Guid Id { get; set; }
        public uint Version { get; set; }
        public bool Selected { get; set; }
        public string? Account { get; set; }
    }

    public IReadOnlyList<BankPostItem> Chosen() =>
        [.. Lines.Where(l => l.Selected && l.Id != Guid.Empty).Take(BankService.PageSize).Select(l => new BankPostItem(l.Id, l.Version, l.Account))];

    /// <summary>Kullanıcının bu satıra yazdığı hesap (hata sonrası form yeniden çizilince kaybolmasın).</summary>
    public string? AccountOf(Guid id) => Lines.Find(l => l.Id == id)?.Account;
}
