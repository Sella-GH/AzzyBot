using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;

namespace AzzyBot.Data.Services.General;

/// <summary>
/// Lets <c language="bash">dotnet ef</c> build the context without the settings of the bot and without a database.
/// </summary>
public sealed class AzzyDbContextFactory : IDesignTimeDbContextFactory<AzzyDbContext>
{
    public AzzyDbContext CreateDbContext(string[] args)
    {
        // The model needs the provider only. A command that reaches a database names it with --connection.
        DbContextOptionsBuilder<AzzyDbContext> builder = new();
        builder.UseNpgsql();

        return new(builder.Options);
    }
}
