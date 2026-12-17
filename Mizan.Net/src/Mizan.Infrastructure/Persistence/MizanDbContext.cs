using Microsoft.AspNetCore.Identity.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;
using Mizan.Domain.Offices;
using Mizan.Infrastructure.Identity;

namespace Mizan.Infrastructure.Persistence;

/// <summary>
/// Veritabanı oturumu. Identity'nin kullanıcı tablolarını içerir (genel rol tabloları yok).
/// Tablo eşlemeleri bu derlemedeki <see cref="IEntityTypeConfiguration{TEntity}"/> sınıflarından okunur.
/// </summary>
public sealed class MizanDbContext(DbContextOptions<MizanDbContext> options)
    : IdentityUserContext<AppUser, Guid>(options)
{
    public DbSet<Office> Offices => Set<Office>();
    public DbSet<Company> Companies => Set<Company>();
    public DbSet<Document> Documents => Set<Document>();
    public DbSet<CompanyInvite> CompanyInvites => Set<CompanyInvite>();
    public DbSet<StaffInvite> StaffInvites => Set<StaffInvite>();
    public DbSet<RefreshSession> RefreshSessions => Set<RefreshSession>();
    public DbSet<Mizan.Domain.Records.CompanyRecord> CompanyRecords => Set<Mizan.Domain.Records.CompanyRecord>();
    public DbSet<Mizan.Domain.Books.ManualEntry> ManualEntries => Set<Mizan.Domain.Books.ManualEntry>();
    public DbSet<Mizan.Domain.Banking.BankStatement> BankStatements => Set<Mizan.Domain.Banking.BankStatement>();
    public DbSet<Mizan.Domain.Banking.BankLine> BankLines => Set<Mizan.Domain.Banking.BankLine>();
    public DbSet<DocumentRequest> DocumentRequests => Set<DocumentRequest>();
    public DbSet<Mizan.Domain.Offices.Filing> Filings => Set<Mizan.Domain.Offices.Filing>();
    public DbSet<Mizan.Domain.Offices.ClientFee> ClientFees => Set<Mizan.Domain.Offices.ClientFee>();
    public DbSet<Mizan.Domain.Offices.FeeEntry> FeeEntries => Set<Mizan.Domain.Offices.FeeEntry>();
    public DbSet<Mizan.Domain.Offices.OfficeTask> OfficeTasks => Set<Mizan.Domain.Offices.OfficeTask>();

    protected override void OnModelCreating(ModelBuilder builder)
    {
        base.OnModelCreating(builder);
        builder.ApplyConfigurationsFromAssembly(typeof(MizanDbContext).Assembly);
    }
}
