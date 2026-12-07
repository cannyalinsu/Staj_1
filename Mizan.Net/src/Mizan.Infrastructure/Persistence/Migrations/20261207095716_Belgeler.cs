using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Mizan.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261207095716_Belgeler : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.CreateTable(
            name: "Documents",
            columns: table => new
            {
                Id = table.Column<Guid>(type: "uuid", nullable: false),
                CompanyId = table.Column<Guid>(type: "uuid", nullable: false),
                Direction = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                Type = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                Status = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                Source = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                PartyName = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: true),
                PartyTaxId = table.Column<string>(type: "character varying(11)", maxLength: 11, nullable: true),
                BuyerTaxId = table.Column<string>(type: "character varying(11)", maxLength: 11, nullable: true),
                Number = table.Column<string>(type: "character varying(50)", maxLength: 50, nullable: true),
                ZNo = table.Column<string>(type: "character varying(50)", maxLength: 50, nullable: true),
                Ettn = table.Column<string>(type: "character varying(36)", maxLength: 36, nullable: true),
                Date = table.Column<DateOnly>(type: "date", nullable: true),
                Total = table.Column<decimal>(type: "numeric(18,2)", precision: 18, scale: 2, nullable: true),
                Payment = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                Category = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                Note = table.Column<string>(type: "character varying(1000)", maxLength: 1000, nullable: true),
                Uncertain = table.Column<string[]>(type: "text[]", nullable: false),
                CreatedBy = table.Column<Guid>(type: "uuid", nullable: false),
                CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                ReviewedBy = table.Column<Guid>(type: "uuid", nullable: true),
                ReviewedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                xmin = table.Column<uint>(type: "xid", rowVersion: true, nullable: false),
                Lines = table.Column<string>(type: "jsonb", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_Documents", x => x.Id);
                table.ForeignKey(
                    name: "FK_Documents_Companies_CompanyId",
                    column: x => x.CompanyId,
                    principalTable: "Companies",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Restrict);
            });

        migrationBuilder.CreateIndex(
            name: "IX_Documents_CompanyId_Ettn",
            table: "Documents",
            columns: new[] { "CompanyId", "Ettn" });

        migrationBuilder.CreateIndex(
            name: "IX_Documents_CompanyId_Status",
            table: "Documents",
            columns: new[] { "CompanyId", "Status" });
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(
            name: "Documents");
    }
}
