using System;
using System.Diagnostics.CodeAnalysis;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Data;

using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;

using Npgsql;

namespace AzzyBot.Bot.Extensions.General;

[SuppressMessage("Design", "CA1034:Nested types should not be visible", Justification = "https://github.com/dotnet/sdk/issues/51681")]
public static class IHostExtensions
{
    extension(IHost app)
    {
        public Task ApplyDbMigrationsAsync()
        {
            ArgumentNullException.ThrowIfNull(app);

            return app.ApplyDbMigrationsCoreAsync();
        }

        private async Task ApplyDbMigrationsCoreAsync()
        {
            await using AsyncServiceScope scope = app.Services.CreateAsyncScope();
            TimeProvider timeProvider = scope.ServiceProvider.GetRequiredService<TimeProvider>();
            IDbContextFactory<AzzyDbContext> factory = scope.ServiceProvider.GetRequiredService<IDbContextFactory<AzzyDbContext>>();
            await using AzzyDbContext dbContext = await factory.CreateDbContextAsync();

            bool isOnline = false;
            while (!isOnline)
            {
                try
                {
                    if ((await dbContext.Database.GetPendingMigrationsAsync()).Any())
                        await dbContext.Database.MigrateAsync();

                    isOnline = true;
                }
                catch (Exception exception) when (exception is NpgsqlException or RetryLimitExceededException)
                {
                    // EnableRetryOnFailure wraps the NpgsqlException after its own retries.
                    await Console.Out.WriteLineAsync("Database is not online yet. Retrying in 5 seconds...");
                    await Task.Delay(TimeSpan.FromSeconds(5), timeProvider);
                }
            }
        }
    }
}
