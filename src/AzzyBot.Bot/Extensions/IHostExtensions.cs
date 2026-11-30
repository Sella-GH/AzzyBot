using System;
using System.Diagnostics.CodeAnalysis;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Data.Services;

using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;

using Npgsql;

namespace AzzyBot.Bot.Extensions;

[SuppressMessage("Design", "CA1034:Nested types should not be visible", Justification = "https://github.com/dotnet/sdk/issues/51681")]
public static class IHostExtensions
{
    extension(IHost app)
    {
        public async Task ApplyDbMigrationsAsync()
        {
            ArgumentNullException.ThrowIfNull(app);

            await using AsyncServiceScope scope = app.Services.CreateAsyncScope();
            IDbContextFactory<AzzyDbContext> factory = scope.ServiceProvider.GetRequiredService<IDbContextFactory<AzzyDbContext>>();
            await using AzzyDbContext db = await factory.CreateDbContextAsync();

            bool isOnline = false;
            while (!isOnline)
            {
                try
                {
                    if ((await db.Database.GetPendingMigrationsAsync()).Any())
                        await db.Database.MigrateAsync();

                    isOnline = true;
                }
                catch (Exception ex) when (ex is NpgsqlException or RetryLimitExceededException)
                {
                    // EnableRetryOnFailure wraps the NpgsqlException after its own retries
                    await Console.Out.WriteLineAsync("Database is not online yet. Retrying in 5 seconds...");
                    await Task.Delay(TimeSpan.FromSeconds(5));
                }
            }
        }

        public async Task DisposeSafelyAsync()
        {
            ArgumentNullException.ThrowIfNull(app);

            // DSharpPlus throws when it disposes the already disconnected client, .NET 11 collects several errors into an AggregateException
            try
            {
                if (app is IAsyncDisposable asyncApp)
                {
                    await asyncApp.DisposeAsync();
                }
                else
                {
                    app.Dispose();
                }
            }
            catch (Exception ex) when (string.Equals(ex.Source, "DSharpPlus", StringComparison.Ordinal) || ex is AggregateException)
            {
                await Console.Error.WriteLineAsync($"Ignored an error while disposing the services: {ex.Message}");
            }
        }
    }
}
