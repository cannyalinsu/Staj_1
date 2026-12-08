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

/// <summary><c>Kind</c>: <c>company</c> (mükellef olarak firmaya) ya da <c>office</c> (büroya çalışan); <c>Id</c> ona göre.</summary>
public sealed record JoinResponse(Guid CompanyId, string Kind, string Name);

/// <summary>Mobilden firma ekleme/düzenleme. <c>OfficeId</c> yalnız birden çok bürosu olan sahip için gerekir (eklemede).
/// <c>Version</c> düzenlemede zorunlu: <see cref="CompanyDto.Version"/>; arada değiştiyse reddedilir.</summary>
public sealed record CompanyRequest(string Name, string TaxId, BookType BookType, bool HasCar, string? Address, string? TaxOffice,
    Guid? OfficeId = null, uint? Version = null);

public sealed record CompanyCreated(Guid Id);

public sealed record InviteResponse(string Code, DateTimeOffset ExpiresAt);

public sealed record CompanyDto(Guid Id, string Name, string TaxId, BookType BookType, CompanyRole Role,
    bool HasCar, string Address, string TaxOffice, string? OfficeName, uint Version);

public sealed record StaffDto(Guid Id, string DisplayName, string Email, int Companies);

/// <summary>Büro sahibinin bürosu: çalışanlar ve kullanılmamış çalışan davet sayısı.</summary>
public sealed record OfficeDto(Guid Id, string Name, IReadOnlyList<StaffDto> Staff, int ActiveInvites);

public sealed record CompanyStaffDto(Guid Id, string DisplayName, string Email, bool Assigned);

public sealed record AssignRequest(bool Assigned);

public sealed record MeResponse(Guid Id, string DisplayName, string Email, IReadOnlyList<CompanyDto> Companies);

public sealed record VatLineDto(int Rate, decimal Base, decimal Vat);

public sealed record InvoiceItemDto(string Name, decimal Qty, string? Unit, decimal Price, int Rate);

/// <summary>Değişiklikten sonraki sürüm: istemci bir sonraki değişiklikte bunu gönderir.</summary>
public sealed record VersionResponse(uint Version);

/// <summary>Belgenin düzenlenebilir alanları.</summary>
public sealed record DocumentFields(
    Direction Direction, DocType Type, string? PartyName, string? PartyTaxId, string? BuyerTaxId,
    string? Number, string? ZNo, string? Ettn, DateOnly? Date, IReadOnlyList<VatLineDto>? Lines,
    decimal? Total, Payment Payment, Category Category, IReadOnlyList<string>? Uncertain,
    IReadOnlyList<InvoiceItemDto>? Items = null, string? PartyAddress = null, string? PartyTaxOffice = null)
{
    public DocumentData ToData() => new(Direction, Type, PartyName, PartyTaxId, BuyerTaxId, Number, ZNo, Ettn, Date,
        [.. (Lines ?? []).Select(l => new VatLine(l.Rate, l.Base, l.Vat))], Total, Payment, Category, Uncertain,
        [.. (Items ?? []).Select(i => new InvoiceItem(i.Name, i.Qty, i.Unit ?? "", i.Price, i.Rate))], PartyAddress, PartyTaxOffice);
}

/// <param name="RequestId">İstemcinin ürettiği istek kimliği (isteğe bağlı): yanıt kaybolup aynı istek yeniden
/// gönderilirse belge çoğalmaz, aynı belgenin kimliği döner.</param>
public sealed record CreateDocumentRequest(DocumentFields Document, DocSource Source, bool Submit, Guid? RequestId = null);

public sealed record DeleteAccountRequest(string Password);

public sealed record ForgotPasswordRequest(string Email);

public sealed record ResetPasswordRequest(string Email, string Code, string NewPassword);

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
    IReadOnlyList<InvoiceItemDto> Items, string? PartyAddress, string? PartyTaxOffice, bool HasImage,
    IReadOnlyList<IssueDto>? Issues = null, IReadOnlyList<EntryDto>? Entries = null)
{
    public static DocumentDto From(Document d, uint version) => new(
        d.Id, d.CompanyId, d.Direction, d.Type, d.Status, d.Source, d.PartyName, d.PartyTaxId, d.BuyerTaxId,
        d.Number, d.ZNo, d.Ettn, d.Date, [.. d.Lines.Select(l => new VatLineDto(l.Rate, l.Base, l.Vat))],
        d.Total, d.Payment, d.Category, d.Note, [.. d.Uncertain], d.CreatedAt, version,
        [.. d.Items.Select(i => new InvoiceItemDto(i.Name, i.Qty, i.Unit, i.Price, i.Rate))], d.PartyAddress, d.PartyTaxOffice, d.HasImage);

    public static DocumentDto From(DocumentView v) => From(v.Document, v.Version) with
    {
        Issues = [.. v.Issues.Select(i => new IssueDto(i.Level, i.Text))],
        Entries = [.. v.Entries.Select(e => new EntryDto(e.Account, e.Name, e.Debit, e.Credit, e.Note))],
    };
}
