using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Identity;

namespace Mizan.Infrastructure.Persistence;

// Enum'lar sayı değil metin olarak saklanır: sıra değişse de veri bozulmaz, sorguda okunur.
// Kullanıcı silinince üyelik ve atama satırları da silinir (KVKK); firma ve büro kalır.

internal sealed class AppUserConfiguration : IEntityTypeConfiguration<AppUser>
{
    public void Configure(EntityTypeBuilder<AppUser> b) =>
        b.Property(u => u.DisplayName).HasMaxLength(AppUser.DisplayNameMax);
}

internal sealed class OfficeConfiguration : IEntityTypeConfiguration<Office>
{
    public void Configure(EntityTypeBuilder<Office> b)
    {
        b.Property(o => o.Name).HasMaxLength(Office.NameMax);
        b.Property(o => o.ExportSettings).HasMaxLength(Domain.Exports.ExportSettings.JsonMax);
        b.Ignore(o => o.ExportLayouts);
        b.OwnsMany(o => o.Members, m =>
        {
            m.ToTable("OfficeMembers");
            m.WithOwner().HasForeignKey(x => x.OfficeId);
            m.HasKey(x => new { x.OfficeId, x.UserId });
            m.Property(x => x.Role).HasConversion<string>().HasMaxLength(20);
            m.HasOne<AppUser>().WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
            m.HasIndex(x => x.UserId);
        });
    }
}

internal sealed class CompanyConfiguration : IEntityTypeConfiguration<Company>
{
    public const string CompanyVersion = "Version";

    public void Configure(EntityTypeBuilder<Company> b)
    {
        b.Property(c => c.Name).HasMaxLength(Company.NameMax);
        b.Property(c => c.TaxId).HasMaxLength(11);
        b.Property(c => c.BookType).HasConversion<string>().HasMaxLength(20);
        b.Property(c => c.Address).HasMaxLength(Company.AddressMax);
        b.Property(c => c.TaxOffice).HasMaxLength(Company.TaxOfficeMax);

        // Eşzamanlı düzenleme: PostgreSQL'in satır sürümü (xmin). Formdaki sürüm eskiyse kayıt reddedilir.
        b.Property<uint>(CompanyVersion).IsRowVersion();

        // Büro silinmek istenirse önce firmaları taşınmalı/silinmeli: sessizce firma kaybolmaz.
        b.HasOne(c => c.Office).WithMany().HasForeignKey(c => c.OfficeId).OnDelete(DeleteBehavior.Restrict);

        // Aynı büroda aynı vergi numarasıyla ikinci firma açılamaz.
        b.HasIndex(c => new { c.OfficeId, c.TaxId }).IsUnique();

        b.OwnsMany(c => c.Members, m =>
        {
            m.ToTable("CompanyMembers");
            m.WithOwner().HasForeignKey(x => x.CompanyId);
            m.HasKey(x => new { x.CompanyId, x.UserId });
            m.HasOne<AppUser>().WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
            m.HasIndex(x => x.UserId);
        });

        b.OwnsMany(c => c.Assignments, a =>
        {
            a.ToTable("CompanyAssignments");
            a.WithOwner().HasForeignKey(x => x.CompanyId);
            a.HasKey(x => new { x.CompanyId, x.UserId });
            a.HasOne<AppUser>().WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
            a.HasIndex(x => x.UserId);
        });
    }
}

internal sealed class DocumentConfiguration : IEntityTypeConfiguration<Document>
{
    public void Configure(EntityTypeBuilder<Document> b)
    {
        b.Property(d => d.Direction).HasConversion<string>().HasMaxLength(20);
        b.Property(d => d.Type).HasConversion<string>().HasMaxLength(20);
        b.Property(d => d.Status).HasConversion<string>().HasMaxLength(20);
        b.Property(d => d.Source).HasConversion<string>().HasMaxLength(20);
        b.Property(d => d.Payment).HasConversion<string>().HasMaxLength(20);
        b.Property(d => d.Category).HasConversion<string>().HasMaxLength(20);
        // Eski kayıtlar (yalnız JPEG yüklenebiliyordu) Jpeg sayılır.
        b.Property(d => d.FileKind).HasConversion<string>().HasMaxLength(10).HasDefaultValue(FileKind.Jpeg).HasSentinel((FileKind)(-1));
        b.Property(d => d.PartyName).HasMaxLength(Document.PartyNameMax);
        b.Property(d => d.PartyTaxId).HasMaxLength(11);
        b.Property(d => d.BuyerTaxId).HasMaxLength(11);
        b.Property(d => d.Number).HasMaxLength(Document.NumberMax);
        b.Property(d => d.ZNo).HasMaxLength(Document.NumberMax);
        b.Property(d => d.Ettn).HasMaxLength(Document.EttnMax);
        b.Property(d => d.Note).HasMaxLength(Document.NoteMax);
        b.Property(d => d.Total).HasPrecision(18, 2);

        // İki müşavir aynı belgeye aynı anda karar verirse ikincisi reddedilir (xmin).
        b.Property<uint>(CompanyConfiguration.CompanyVersion).IsRowVersion();

        // KDV satırları belgeyle birlikte okunur/yazılır; ayrı tabloya gerek yok.
        b.ComplexCollection(d => d.Lines, l => l.ToJson());
        b.PrimitiveCollection(d => d.Uncertain).HasField("_uncertain");
        b.ComplexCollection(d => d.Items, i => i.ToJson());
        b.HasIndex(d => new { d.CreatedBy, d.ClientRequestId }).IsUnique().HasFilter("\"ClientRequestId\" IS NOT NULL");
        b.Property(d => d.PartyAddress).HasMaxLength(Document.AddressMax);
        b.Property(d => d.PartyTaxOffice).HasMaxLength(Document.TaxOfficeMax);

        // VUK saklama süresi: firma silinmek istenirse belgeler sessizce gitmez.
        b.HasOne<Company>().WithMany().HasForeignKey(d => d.CompanyId).OnDelete(DeleteBehavior.Restrict);

        // Ekleyen/karar veren kişi silinse de (KVKK) belge kalır: kullanıcıya yabancı anahtar yok.
        b.HasIndex(d => new { d.CompanyId, d.Status });
        b.HasIndex(d => new { d.CompanyId, d.Ettn });
    }
}

internal sealed class CompanyRecordConfiguration : IEntityTypeConfiguration<Mizan.Domain.Records.CompanyRecord>
{
    public void Configure(EntityTypeBuilder<Mizan.Domain.Records.CompanyRecord> b)
    {
        b.Property(r => r.Id).ValueGeneratedNever();   // kimliği istemci verir
        b.Property(r => r.Kind).HasConversion<string>().HasMaxLength(20);
        b.Property(r => r.Data).HasColumnType("jsonb");
        b.HasIndex(r => new { r.CompanyId, r.Kind });
        // Personel ve cari kayıtları da firmanın defteridir: firma silinirken sessizce gitmez.
        b.HasOne<Company>().WithMany().HasForeignKey(r => r.CompanyId).OnDelete(DeleteBehavior.Restrict);
    }
}

internal sealed class ManualEntryConfiguration : IEntityTypeConfiguration<Mizan.Domain.Books.ManualEntry>
{
    public void Configure(EntityTypeBuilder<Mizan.Domain.Books.ManualEntry> b)
    {
        b.Property(e => e.Description).HasMaxLength(Mizan.Domain.Books.ManualEntry.DescriptionMax);
        b.Property(e => e.Kind).HasConversion<string>().HasMaxLength(16);
        // Satırlar fişle birlikte okunur/yazılır (jsonb); tutarlar alan adıyla decimal saklanır.
        b.ComplexCollection(e => e.Lines, l => l.ToJson());
        b.HasIndex(e => new { e.CompanyId, e.Date });

        // İki müşavir aynı fişi aynı anda değiştirirse ikincisi reddedilir (xmin).
        b.Property<uint>(CompanyConfiguration.CompanyVersion).IsRowVersion();

        // Fiş firmanın defteridir: firma silinirken sessizce gitmez.
        b.HasOne<Company>().WithMany().HasForeignKey(e => e.CompanyId).OnDelete(DeleteBehavior.Restrict);
    }
}

internal sealed class DocumentRequestConfiguration : IEntityTypeConfiguration<DocumentRequest>
{
    public void Configure(EntityTypeBuilder<DocumentRequest> b)
    {
        b.Property(r => r.Title).HasMaxLength(DocumentRequest.TitleMax);
        b.Property(r => r.Note).HasMaxLength(DocumentRequest.NoteMax);
        b.Property(r => r.Reply).HasMaxLength(DocumentRequest.ReplyMax);
        b.Property(r => r.Status).HasConversion<string>().HasMaxLength(16);
        b.HasIndex(r => new { r.CompanyId, r.Status });

        // Mükellef ve müşavir aynı isteğe aynı anda yazarsa ikincisi reddedilir (xmin).
        b.Property<uint>(CompanyConfiguration.CompanyVersion).IsRowVersion();

        // İstek defter kaydı değil: firma silinince gider; yanıttaki taslak belge silinirse bağ kalkar.
        b.HasOne<Company>().WithMany().HasForeignKey(r => r.CompanyId).OnDelete(DeleteBehavior.Cascade);
        b.HasOne<Document>().WithMany().HasForeignKey(r => r.DocumentId).OnDelete(DeleteBehavior.SetNull);
    }
}

internal sealed class FilingConfiguration : IEntityTypeConfiguration<Mizan.Domain.Offices.Filing>
{
    public void Configure(EntityTypeBuilder<Mizan.Domain.Offices.Filing> b)
    {
        b.Property(f => f.Kind).HasConversion<string>().HasMaxLength(16);
        b.Property(f => f.State).HasConversion<string>().HasMaxLength(16);
        b.Property(f => f.Note).HasMaxLength(Mizan.Domain.Offices.Filing.NoteMax);
        b.HasIndex(f => new { f.CompanyId, f.Kind, f.Period }).IsUnique();
        // Takip işareti defter kaydı değil: firma silinince gider.
        b.HasOne<Company>().WithMany().HasForeignKey(f => f.CompanyId).OnDelete(DeleteBehavior.Cascade);
    }
}

internal sealed class ClientFeeConfiguration : IEntityTypeConfiguration<Mizan.Domain.Offices.ClientFee>
{
    public void Configure(EntityTypeBuilder<Mizan.Domain.Offices.ClientFee> b)
    {
        b.HasKey(f => f.CompanyId);
        b.Property(f => f.Amount).HasPrecision(18, 2);
        b.HasOne<Company>().WithOne().HasForeignKey<Mizan.Domain.Offices.ClientFee>(f => f.CompanyId).OnDelete(DeleteBehavior.Cascade);
    }
}

internal sealed class FeeEntryConfiguration : IEntityTypeConfiguration<Mizan.Domain.Offices.FeeEntry>
{
    public void Configure(EntityTypeBuilder<Mizan.Domain.Offices.FeeEntry> b)
    {
        b.Property(e => e.Kind).HasConversion<string>().HasMaxLength(16);
        b.Property(e => e.Amount).HasPrecision(18, 2);
        b.Property(e => e.Note).HasMaxLength(Mizan.Domain.Offices.FeeEntry.NoteMax);
        b.HasIndex(e => new { e.CompanyId, e.Date });
        // Aylık tahakkuk firma ve ay başına tek (iki sekmeden aynı anda basılsa da).
        b.HasIndex(e => new { e.CompanyId, e.Period }).IsUnique().HasFilter("\"Period\" IS NOT NULL");
        // Ücret hareketi olan firma silinmez (büronun alacak kaydı sessizce kaybolmasın).
        b.HasOne<Company>().WithMany().HasForeignKey(e => e.CompanyId).OnDelete(DeleteBehavior.Restrict);
    }
}

internal sealed class OfficeTaskConfiguration : IEntityTypeConfiguration<Mizan.Domain.Offices.OfficeTask>
{
    public void Configure(EntityTypeBuilder<Mizan.Domain.Offices.OfficeTask> b)
    {
        b.Property(t => t.Title).HasMaxLength(Mizan.Domain.Offices.OfficeTask.TitleMax);
        b.Property(t => t.Note).HasMaxLength(Mizan.Domain.Offices.OfficeTask.NoteMax);
        b.Property<uint>(CompanyConfiguration.CompanyVersion).IsRowVersion();
        b.HasIndex(t => new { t.OfficeId, t.DoneAt });
        b.HasIndex(t => t.AssigneeId);
        b.HasOne<Office>().WithMany().HasForeignKey(t => t.OfficeId).OnDelete(DeleteBehavior.Cascade);
        // Firma silinince iş kalır, firma bağı kalkar; sorumlu hesabını silerse iş sahipsiz kalır.
        b.HasOne<Company>().WithMany().HasForeignKey(t => t.CompanyId).OnDelete(DeleteBehavior.SetNull);
        b.HasOne<AppUser>().WithMany().HasForeignKey(t => t.AssigneeId).OnDelete(DeleteBehavior.SetNull);
    }
}

internal sealed class BankStatementConfiguration : IEntityTypeConfiguration<Mizan.Domain.Banking.BankStatement>
{
    public void Configure(EntityTypeBuilder<Mizan.Domain.Banking.BankStatement> b)
    {
        b.Property(s => s.Account).HasMaxLength(21);
        b.Property(s => s.FileName).HasMaxLength(Mizan.Domain.Banking.BankStatement.FileNameMax);
        b.HasIndex(s => new { s.CompanyId, s.ImportedAt });
        b.HasOne<Company>().WithMany().HasForeignKey(s => s.CompanyId).OnDelete(DeleteBehavior.Restrict);
    }
}

internal sealed class BankLineConfiguration : IEntityTypeConfiguration<Mizan.Domain.Banking.BankLine>
{
    public void Configure(EntityTypeBuilder<Mizan.Domain.Banking.BankLine> b)
    {
        b.Property(l => l.Account).HasMaxLength(21);
        b.Property(l => l.CounterAccount).HasMaxLength(21);
        b.Property(l => l.Description).HasMaxLength(Mizan.Domain.Books.ManualEntry.DescriptionMax);
        b.Property(l => l.Fingerprint).HasMaxLength(64);
        b.Property(l => l.Amount).HasPrecision(18, 2);
        b.Property(l => l.Balance).HasPrecision(18, 2);
        b.Property(l => l.Status).HasConversion<string>().HasMaxLength(16);

        // Aynı hareket (örtüşen iki ekstre) bir kez eklenir.
        b.HasIndex(l => new { l.CompanyId, l.Fingerprint }).IsUnique();
        b.HasIndex(l => new { l.CompanyId, l.Status, l.Date });
        b.HasIndex(l => l.ManualEntryId);

        // İki müşavir aynı hareketi aynı anda işlerse ikincisi reddedilir (xmin).
        b.Property<uint>(CompanyConfiguration.CompanyVersion).IsRowVersion();

        b.HasOne<Mizan.Domain.Banking.BankStatement>().WithMany().HasForeignKey(l => l.StatementId).OnDelete(DeleteBehavior.Cascade);
        b.HasOne<Company>().WithMany().HasForeignKey(l => l.CompanyId).OnDelete(DeleteBehavior.Restrict);
        // Fiş silinirken hareket önce bekleyene alınır (JournalService); veritabanı da bağlı fişin silinmesine izin vermez.
        b.HasOne<Mizan.Domain.Books.ManualEntry>().WithMany().HasForeignKey(l => l.ManualEntryId).OnDelete(DeleteBehavior.Restrict);
    }
}

internal sealed class CompanyInviteConfiguration : IEntityTypeConfiguration<CompanyInvite>
{
    public void Configure(EntityTypeBuilder<CompanyInvite> b)
    {
        b.Property(i => i.CodeHash).HasMaxLength(64);
        b.HasIndex(i => i.CodeHash).IsUnique();
        b.HasIndex(i => new { i.CompanyId, i.ExpiresAt });
        b.HasOne<Company>().WithMany().HasForeignKey(i => i.CompanyId).OnDelete(DeleteBehavior.Cascade);

        // Aynı kodu aynı anda iki kişi kullanırsa ikincisi reddedilir.
        b.Property<uint>(CompanyConfiguration.CompanyVersion).IsRowVersion();
    }
}

internal sealed class StaffInviteConfiguration : IEntityTypeConfiguration<StaffInvite>
{
    public void Configure(EntityTypeBuilder<StaffInvite> b)
    {
        b.Property(i => i.CodeHash).HasMaxLength(64);
        b.HasIndex(i => i.CodeHash).IsUnique();
        b.HasIndex(i => new { i.OfficeId, i.ExpiresAt });
        b.HasOne<Office>().WithMany().HasForeignKey(i => i.OfficeId).OnDelete(DeleteBehavior.Cascade);

        // Aynı kodu aynı anda iki kişi kullanırsa ikincisi reddedilir.
        b.Property<uint>(CompanyConfiguration.CompanyVersion).IsRowVersion();
    }
}

internal sealed class RefreshSessionConfiguration : IEntityTypeConfiguration<Identity.RefreshSession>
{
    public void Configure(EntityTypeBuilder<Identity.RefreshSession> b)
    {
        b.HasIndex(s => s.UserId);
        b.HasOne<Identity.AppUser>().WithMany().HasForeignKey(s => s.UserId).OnDelete(DeleteBehavior.Cascade);
    }
}
