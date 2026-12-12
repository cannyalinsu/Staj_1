using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Mizan.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261212121927_BankaEkstresi : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.CreateTable(
            name: "BankStatements",
            columns: table => new
            {
                Id = table.Column<Guid>(type: "uuid", nullable: false),
                CompanyId = table.Column<Guid>(type: "uuid", nullable: false),
                Account = table.Column<string>(type: "character varying(21)", maxLength: 21, nullable: false),
                FileName = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                ImportedBy = table.Column<Guid>(type: "uuid", nullable: false),
                ImportedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                FirstDate = table.Column<DateOnly>(type: "date", nullable: true),
                LastDate = table.Column<DateOnly>(type: "date", nullable: true),
                LineCount = table.Column<int>(type: "integer", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_BankStatements", x => x.Id);
                table.ForeignKey(
                    name: "FK_BankStatements_Companies_CompanyId",
                    column: x => x.CompanyId,
                    principalTable: "Companies",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Restrict);
            });

        migrationBuilder.CreateTable(
            name: "BankLines",
            columns: table => new
            {
                Id = table.Column<Guid>(type: "uuid", nullable: false),
                CompanyId = table.Column<Guid>(type: "uuid", nullable: false),
                StatementId = table.Column<Guid>(type: "uuid", nullable: false),
                Account = table.Column<string>(type: "character varying(21)", maxLength: 21, nullable: false),
                Row = table.Column<int>(type: "integer", nullable: false),
                Date = table.Column<DateOnly>(type: "date", nullable: false),
                Description = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: false),
                Amount = table.Column<decimal>(type: "numeric(18,2)", precision: 18, scale: 2, nullable: false),
                Balance = table.Column<decimal>(type: "numeric(18,2)", precision: 18, scale: 2, nullable: true),
                Fingerprint = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                Status = table.Column<string>(type: "character varying(16)", maxLength: 16, nullable: false),
                ManualEntryId = table.Column<Guid>(type: "uuid", nullable: true),
                DocumentId = table.Column<Guid>(type: "uuid", nullable: true),
                CounterAccount = table.Column<string>(type: "character varying(21)", maxLength: 21, nullable: true),
                UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                xmin = table.Column<uint>(type: "xid", rowVersion: true, nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_BankLines", x => x.Id);
                table.ForeignKey(
                    name: "FK_BankLines_BankStatements_StatementId",
                    column: x => x.StatementId,
                    principalTable: "BankStatements",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "FK_BankLines_Companies_CompanyId",
                    column: x => x.CompanyId,
                    principalTable: "Companies",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Restrict);
                table.ForeignKey(
                    name: "FK_BankLines_ManualEntries_ManualEntryId",
                    column: x => x.ManualEntryId,
                    principalTable: "ManualEntries",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Restrict);
            });

        migrationBuilder.CreateIndex(
            name: "IX_BankLines_CompanyId_Fingerprint",
            table: "BankLines",
            columns: new[] { "CompanyId", "Fingerprint" },
            unique: true);

        migrationBuilder.CreateIndex(
            name: "IX_BankLines_CompanyId_Status_Date",
            table: "BankLines",
            columns: new[] { "CompanyId", "Status", "Date" });

        migrationBuilder.CreateIndex(
            name: "IX_BankLines_ManualEntryId",
            table: "BankLines",
            column: "ManualEntryId");

        migrationBuilder.CreateIndex(
            name: "IX_BankLines_StatementId",
            table: "BankLines",
            column: "StatementId");

        migrationBuilder.CreateIndex(
            name: "IX_BankStatements_CompanyId_ImportedAt",
            table: "BankStatements",
            columns: new[] { "CompanyId", "ImportedAt" });
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(
            name: "BankLines");

        migrationBuilder.DropTable(
            name: "BankStatements");
    }
}
