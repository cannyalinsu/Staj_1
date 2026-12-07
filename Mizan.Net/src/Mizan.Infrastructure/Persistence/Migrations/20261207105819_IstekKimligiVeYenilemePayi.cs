using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Mizan.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261207105819_IstekKimligiVeYenilemePayi : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<DateTimeOffset>(
            name: "RotatedAt",
            table: "RefreshSessions",
            type: "timestamp with time zone",
            nullable: true);

        migrationBuilder.AddColumn<Guid>(
            name: "ClientRequestId",
            table: "Documents",
            type: "uuid",
            nullable: true);

        migrationBuilder.CreateIndex(
            name: "IX_Documents_CreatedBy_ClientRequestId",
            table: "Documents",
            columns: new[] { "CreatedBy", "ClientRequestId" },
            unique: true,
            filter: "\"ClientRequestId\" IS NOT NULL");
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropIndex(
            name: "IX_Documents_CreatedBy_ClientRequestId",
            table: "Documents");

        migrationBuilder.DropColumn(
            name: "RotatedAt",
            table: "RefreshSessions");

        migrationBuilder.DropColumn(
            name: "ClientRequestId",
            table: "Documents");
    }
}
