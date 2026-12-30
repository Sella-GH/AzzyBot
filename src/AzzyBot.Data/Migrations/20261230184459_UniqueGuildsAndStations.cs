using System;

using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace AzzyBot.Data.Migrations;

/// <inheritdoc />
public partial class _20261230184459_UniqueGuildsAndStations : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        // One row for each server stays: the one that is set up, otherwise the older one.
        // The database deletes what belongs to a deleted row with it.
        migrationBuilder.Sql(
            """
            DELETE FROM "Guilds"
            WHERE "Id" IN (
                SELECT ranked."Id"
                FROM (
                    SELECT "Id", ROW_NUMBER() OVER (PARTITION BY "UniqueId" ORDER BY "ConfigSet" DESC, "Id") AS "Place"
                    FROM "Guilds"
                ) AS ranked
                WHERE ranked."Place" > 1
            );
            """);

        // One row for each station number stays: the one that had the number first.
        // The xmin of a row tells when it was last written, so a later write of that row, such as a new encryption key, hides the order.
        // The older one stays where one transaction wrote both.
        migrationBuilder.Sql(
            """
            DELETE FROM "AzuraCastStations"
            WHERE "Id" IN (
                SELECT ranked."Id"
                FROM (
                    SELECT "Id", ROW_NUMBER() OVER (PARTITION BY "AzuraCastId", "StationId" ORDER BY age(xmin) DESC, "Id") AS "Place"
                    FROM "AzuraCastStations"
                ) AS ranked
                WHERE ranked."Place" > 1
            );
            """);

        migrationBuilder.DropIndex(
            name: "IX_AzuraCastStations_AzuraCastId",
            table: "AzuraCastStations");

        migrationBuilder.CreateIndex(
            name: "IX_Guilds_UniqueId",
            table: "Guilds",
            column: "UniqueId",
            unique: true);

        migrationBuilder.CreateIndex(
            name: "IX_AzuraCastStations_AzuraCastId_StationId",
            table: "AzuraCastStations",
            columns: new[] { "AzuraCastId", "StationId" },
            unique: true);
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
        => throw new NotSupportedException("This migration can delete rows, so restore the backup that was made before it.");
}
