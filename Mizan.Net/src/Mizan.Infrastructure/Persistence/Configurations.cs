using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Mizan.Domain.Companies;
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
