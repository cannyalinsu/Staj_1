using System.Globalization;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Records;

namespace Mizan.Domain.Books;

/// <summary>Cari ekstre satırı. <see cref="Amount"/> artı: karşı taraf bize borçlandı; eksi: biz ona borçlandık.</summary>
public sealed record CariLine(DateOnly Date, string Text, decimal Amount, Guid? DocumentId = null, MoveEntry? Move = null);

/// <summary>Müşteri ya da satıcı hesabı.</summary>
public sealed class CariAccount(string key, string name, string? taxId)
{
    public string Key { get; } = key;
    public string Name { get; } = name;
    public string? TaxId { get; internal set; } = taxId;
    internal List<CariLine> Items { get; } = [];
    public IReadOnlyList<CariLine> Lines => Items;

    /// <summary>Artı: alacağımız (müşteri borçlu). Eksi: borcumuz (satıcıya).</summary>
    public decimal Balance => Money.R2(Items.Sum(l => l.Amount));
    public DateOnly Last => Items.Max(l => l.Date);
}

/// <summary>Cari hesaplar ve tahsilat/ödeme kayıtları (Flutter: lib/domain/cari.dart; aynı girdi aynı sonucu vermeli).</summary>
public static class Cari
{
    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

    public static string Label(this MoveKind kind) => kind == MoveKind.Payment ? "Ödeme" : "Tahsilat";

    public static string Label(this MoveMethod method) => method switch
    {
        MoveMethod.Cash => "Nakit",
        MoveMethod.Cheque => "Çek",
        MoveMethod.Note => "Senet",
        _ => "Banka",
    };

    public static string Label(this PaperStatus status) => status switch
    {
        PaperStatus.Settled => "Kapandı",
        PaperStatus.Bounced => "Karşılıksız",
        _ => "Portföyde",
    };

    /// <summary>Durum adı yöne göre (Flutter Move.statusLabel).</summary>
    public static string StatusLabel(this MoveEntry m)
    {
        ArgumentNullException.ThrowIfNull(m);
        var incoming = m.Kind == MoveKind.Collection;
        return m.Status switch
        {
            PaperStatus.Settled => incoming ? "Tahsil edildi" : "Ödendi",
            PaperStatus.Bounced => "Karşılıksız",
            _ => incoming ? "Portföyde" : "Ödenecek",
        };
    }

    /// <summary>Cari anahtarı: vergi no varsa o, yoksa küçük harfli ad.</summary>
    public static string PartyKey(string? taxId, string? name) =>
        !string.IsNullOrWhiteSpace(taxId) ? taxId.Trim() : (name ?? "").Trim().ToLower(Tr);

    /// <summary>
    /// Vadeli belgeler ve tahsilat/ödemelerden cari hesaplar. Reddedilen ve taslak belge sayılmaz. Tutar yevmiye
    /// kaydının 120/320 satırından alınır (stopajlı makbuzda net tutar), mizanla aynı kalır.
    /// </summary>
    public static IReadOnlyList<CariAccount> Accounts(
        IEnumerable<Document> docs, IEnumerable<MoveEntry> moves, Company company, PostingConfig? config = null)
    {
        ArgumentNullException.ThrowIfNull(docs);
        ArgumentNullException.ThrowIfNull(moves);
        config ??= new PostingConfig();
        var output = new Dictionary<string, CariAccount>(StringComparer.Ordinal);
        CariAccount Account(string? taxId, string name)
        {
            var key = PartyKey(taxId, name);
            if (!output.TryGetValue(key, out var a)) output[key] = a = new CariAccount(key, name, taxId);
            if (a.TaxId is null && taxId is not null) a.TaxId = taxId;
            return a;
        }

        foreach (var d in docs)
        {
            if (d.Payment != Payment.Credit || d.Status is DocStatus.Rejected or DocStatus.Draft) continue;
            var entries = Posting.Suggest(d, company, config);
            var amount = entries.Count > 0
                ? entries.Where(e => e.Account is "120" or "320").Sum(e => e.Debit - e.Credit)
                : (d.IsSale ? 1 : -1) * (d.Total ?? 0);
            if (amount == 0) continue;
            Account(d.PartyTaxId, d.Title).Items.Add(new CariLine(
                d.Day, $"{(d.IsSale ? "Satış" : "Alış")} {d.Number ?? ""}".Trim(), Money.R2(amount), DocumentId: d.Id));
        }
        foreach (var m in moves)
        {
            // Karşılıksız çıkan çek/senet tahsilatı geri alınır.
            if (m.Status == PaperStatus.Bounced) continue;
            var text = $"{m.Kind.Label()} · {m.Method.Label()}{(m.Ref.Length == 0 ? "" : " " + m.Ref)}";
            Account(m.PartyTaxId, m.PartyName).Items.Add(
                new CariLine(m.Date, text, m.Kind == MoveKind.Collection ? -m.Amount : m.Amount, Move: m));
        }
        foreach (var a in output.Values)
        {
            var sorted = a.Items.OrderBy(l => l.Date).ToList();
            a.Items.Clear();
            a.Items.AddRange(sorted);
        }
        return [.. output.Values.OrderByDescending(a => Math.Abs(a.Balance))];
    }

    private static string CashAccount(MoveMethod m, bool incoming) => m switch
    {
        MoveMethod.Cash => "100",
        MoveMethod.Bank => "102",
        MoveMethod.Cheque => incoming ? "101" : "103",
        _ => incoming ? "121" : "321",
    };

    /// <summary>Hareketin kayıtları: (tarih, satırlar). Çek/senet kapanınca ya da karşılıksız çıkınca ikinci kayıt.</summary>
    public static IReadOnlyList<(DateOnly Date, IReadOnlyList<Entry> Entries)> MoveEntries(MoveEntry m)
    {
        ArgumentNullException.ThrowIfNull(m);
        var incoming = m.Kind == MoveKind.Collection;
        var paper = CashAccount(m.Method, incoming);
        var output = new List<(DateOnly, IReadOnlyList<Entry>)>
        {
            (m.Date, incoming
                ? [new Entry(paper, Debit: m.Amount), new Entry("120", Credit: m.Amount, Note: m.PartyName)]
                : [new Entry("320", Debit: m.Amount, Note: m.PartyName), new Entry(paper, Credit: m.Amount)]),
        };
        if (m.IsPaper && m.SettledAt is { } at)
        {
            if (m.Status == PaperStatus.Settled)
            {
                output.Add((at, incoming
                    ? [new Entry("102", Debit: m.Amount), new Entry(paper, Credit: m.Amount, Note: $"{m.Method.Label()} tahsil")]
                    : [new Entry(paper, Debit: m.Amount, Note: $"{m.Method.Label()} ödendi"), new Entry("102", Credit: m.Amount)]));
            }
            else if (m.Status == PaperStatus.Bounced && incoming)
            {
                output.Add((at, [new Entry("120", Debit: m.Amount, Note: $"Karşılıksız {m.Method.Label().ToLower(Tr)}"), new Entry(paper, Credit: m.Amount)]));
            }
        }
        return output;
    }
}
