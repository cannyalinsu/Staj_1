using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;

namespace Mizan.Api.Endpoints;

// Mobil istemcinin gördüğü sözleşme. Enum'lar camelCase metin (Flutter'daki adlarla aynı: receipt, eInvoice...).

public sealed record LoginRequest(string Email, string Password);

public sealed record RefreshRequest(string RefreshToken);

public sealed record RegisterRequest(string DisplayName, string Email, string Password, string InviteCode, bool AcceptPrivacy);

public sealed record JoinRequest(string Code);

public sealed record JoinResponse(Guid CompanyId);

public sealed record InviteResponse(string Code, DateTimeOffset ExpiresAt);

public sealed record CompanyDto(Guid Id, string Name, string TaxId, BookType BookType, CompanyRole Role);

public sealed record MeResponse(Guid Id, string DisplayName, string Email, IReadOnlyList<CompanyDto> Companies);

public sealed record VatLineDto(int Rate, decimal Base, decimal Vat);

/// <summary>Belgenin düzenlenebilir alanları.</summary>
public sealed record DocumentFields(
    Direction Direction, DocType Type, string? PartyName, string? PartyTaxId, string? BuyerTaxId,
    string? Number, string? ZNo, string? Ettn, DateOnly? Date, IReadOnlyList<VatLineDto>? Lines,
    decimal? Total, Payment Payment, Category Category, IReadOnlyList<string>? Uncertain)
{
    public DocumentData ToData() => new(Direction, Type, PartyName, PartyTaxId, BuyerTaxId, Number, ZNo, Ettn, Date,
        [.. (Lines ?? []).Select(l => new VatLine(l.Rate, l.Base, l.Vat))], Total, Payment, Category, Uncertain);
}

public sealed record CreateDocumentRequest(DocumentFields Document, DocSource Source, bool Submit);

public sealed record UpdateDocumentRequest(DocumentFields Document, uint Version);

public sealed record VersionRequest(uint Version);

public sealed record NoteRequest(string Note, uint Version);

public sealed record Pick(Guid Id, uint Version);

public sealed record BulkApproveRequest(IReadOnlyList<Pick> Items);

public sealed record CreatedResponse(Guid Id);

public sealed record IssueDto(Level Level, string Text);

public sealed record EntryDto(string Account, string Name, decimal Debit, decimal Credit, string? Note);

public sealed record DocumentDto(
    Guid Id, Guid CompanyId, Direction Direction, DocType Type, DocStatus Status, DocSource Source,
    string? PartyName, string? PartyTaxId, string? BuyerTaxId, string? Number, string? ZNo, string? Ettn,
    DateOnly? Date, IReadOnlyList<VatLineDto> Lines, decimal? Total, Payment Payment, Category Category,
    string? Note, IReadOnlyList<string> Uncertain, DateTimeOffset CreatedAt, uint Version,
    IReadOnlyList<IssueDto>? Issues = null, IReadOnlyList<EntryDto>? Entries = null)
{
    public static DocumentDto From(Document d, uint version) => new(
        d.Id, d.CompanyId, d.Direction, d.Type, d.Status, d.Source, d.PartyName, d.PartyTaxId, d.BuyerTaxId,
        d.Number, d.ZNo, d.Ettn, d.Date, [.. d.Lines.Select(l => new VatLineDto(l.Rate, l.Base, l.Vat))],
        d.Total, d.Payment, d.Category, d.Note, [.. d.Uncertain], d.CreatedAt, version);

    public static DocumentDto From(DocumentView v) => From(v.Document, v.Version) with
    {
        Issues = [.. v.Issues.Select(i => new IssueDto(i.Level, i.Text))],
        Entries = [.. v.Entries.Select(e => new EntryDto(e.Account, e.Name, e.Debit, e.Credit, e.Note))],
    };
}
