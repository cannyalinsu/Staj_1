using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Mizan.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261217044147_BuroIsleri : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.CreateTable(
            name: "ClientFees",
            columns: table => new
            {
                CompanyId = table.Column<Guid>(type: "uuid", nullable: false),
                Amount = table.Column<decimal>(type: "numeric(18,2)", precision: 18, scale: 2, nullable: false),
                Since = table.Column<DateOnly>(type: "date", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_ClientFees", x => x.CompanyId);
                table.ForeignKey(
                    name: "FK_ClientFees_Companies_CompanyId",
                    column: x => x.CompanyId,
                    principalTable: "Companies",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "FeeEntries",
            columns: table => new
            {
                Id = table.Column<Guid>(type: "uuid", nullable: false),
                CompanyId = table.Column<Guid>(type: "uuid", nullable: false),
                Kind = table.Column<string>(type: "character varying(16)", maxLength: 16, nullable: false),
                Date = table.Column<DateOnly>(type: "date", nullable: false),
                Amount = table.Column<decimal>(type: "numeric(18,2)", precision: 18, scale: 2, nullable: false),
                Note = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                Period = table.Column<DateOnly>(type: "date", nullable: true),
                CreatedBy = table.Column<Guid>(type: "uuid", nullable: false),
                CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_FeeEntries", x => x.Id);
                table.ForeignKey(
                    name: "FK_FeeEntries_Companies_CompanyId",
                    column: x => x.CompanyId,
                    principalTable: "Companies",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Restrict);
            });

        migrationBuilder.CreateTable(
            name: "Filings",
            columns: table => new
            {
                Id = table.Column<Guid>(type: "uuid", nullable: false),
                CompanyId = table.Column<Guid>(type: "uuid", nullable: false),
                Kind = table.Column<string>(type: "character varying(16)", maxLength: 16, nullable: false),
                Period = table.Column<DateOnly>(type: "date", nullable: false),
                State = table.Column<string>(type: "character varying(16)", maxLength: 16, nullable: false),
                FiledOn = table.Column<DateOnly>(type: "date", nullable: true),
                Note = table.Column<string>(type: "character varying(300)", maxLength: 300, nullable: false),
                UpdatedBy = table.Column<Guid>(type: "uuid", nullable: false),
                UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_Filings", x => x.Id);
                table.ForeignKey(
                    name: "FK_Filings_Companies_CompanyId",
                    column: x => x.CompanyId,
                    principalTable: "Companies",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "OfficeTasks",
            columns: table => new
            {
                Id = table.Column<Guid>(type: "uuid", nullable: false),
                OfficeId = table.Column<Guid>(type: "uuid", nullable: false),
                CompanyId = table.Column<Guid>(type: "uuid", nullable: true),
                Title = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                Note = table.Column<string>(type: "character varying(1000)", maxLength: 1000, nullable: false),
                Due = table.Column<DateOnly>(type: "date", nullable: true),
                AssigneeId = table.Column<Guid>(type: "uuid", nullable: true),
                DoneAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                DoneBy = table.Column<Guid>(type: "uuid", nullable: true),
                CreatedBy = table.Column<Guid>(type: "uuid", nullable: false),
                CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                xmin = table.Column<uint>(type: "xid", rowVersion: true, nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_OfficeTasks", x => x.Id);
                table.ForeignKey(
                    name: "FK_OfficeTasks_AspNetUsers_AssigneeId",
                    column: x => x.AssigneeId,
                    principalTable: "AspNetUsers",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.SetNull);
                table.ForeignKey(
                    name: "FK_OfficeTasks_Companies_CompanyId",
                    column: x => x.CompanyId,
                    principalTable: "Companies",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.SetNull);
                table.ForeignKey(
                    name: "FK_OfficeTasks_Offices_OfficeId",
                    column: x => x.OfficeId,
                    principalTable: "Offices",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateIndex(
            name: "IX_FeeEntries_CompanyId_Date",
            table: "FeeEntries",
            columns: new[] { "CompanyId", "Date" });

        migrationBuilder.CreateIndex(
            name: "IX_FeeEntries_CompanyId_Period",
            table: "FeeEntries",
            columns: new[] { "CompanyId", "Period" },
            unique: true,
            filter: "\"Period\" IS NOT NULL");

        migrationBuilder.CreateIndex(
            name: "IX_Filings_CompanyId_Kind_Period",
            table: "Filings",
            columns: new[] { "CompanyId", "Kind", "Period" },
            unique: true);

        migrationBuilder.CreateIndex(
            name: "IX_OfficeTasks_AssigneeId",
            table: "OfficeTasks",
            column: "AssigneeId");

        migrationBuilder.CreateIndex(
            name: "IX_OfficeTasks_CompanyId",
            table: "OfficeTasks",
            column: "CompanyId");

        migrationBuilder.CreateIndex(
            name: "IX_OfficeTasks_OfficeId_DoneAt",
            table: "OfficeTasks",
            columns: new[] { "OfficeId", "DoneAt" });
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(
            name: "ClientFees");

        migrationBuilder.DropTable(
            name: "FeeEntries");

        migrationBuilder.DropTable(
            name: "Filings");

        migrationBuilder.DropTable(
            name: "OfficeTasks");
    }
}
