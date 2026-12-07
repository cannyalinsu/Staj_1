using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Mizan.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261207202428_AktarimAyari : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<string>(
            name: "ExportSettings",
            table: "Offices",
            type: "character varying(32768)",
            maxLength: 32768,
            nullable: true);
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropColumn(
            name: "ExportSettings",
            table: "Offices");
    }
}
