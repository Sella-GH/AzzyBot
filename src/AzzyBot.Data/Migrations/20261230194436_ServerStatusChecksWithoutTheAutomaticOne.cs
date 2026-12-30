using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace AzzyBot.Data.Migrations;

/// <inheritdoc />
public partial class _20261230194436_ServerStatusChecksWithoutTheAutomaticOne : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<bool>(
            name: "ServerStatusOnCommand",
            table: "AzuraCastChecks",
            type: "boolean",
            nullable: false,
            defaultValue: true);

        migrationBuilder.AddColumn<bool>(
            name: "ServerStatusWhileOffline",
            table: "AzuraCastChecks",
            type: "boolean",
            nullable: false,
            defaultValue: true);
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropColumn(
            name: "ServerStatusOnCommand",
            table: "AzuraCastChecks");

        migrationBuilder.DropColumn(
            name: "ServerStatusWhileOffline",
            table: "AzuraCastChecks");
    }
}
