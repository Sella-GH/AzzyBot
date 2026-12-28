using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using NCronJob;

namespace AzzyBot.Bot.CronJobs.AzuraCast;

public sealed class AzuraCheckApiPermissionsJob(IAzuraCastApiService apiService, IDbActions dbActions, IDiscordBotService botService, TimeProvider timeProvider) : IJob<object?>
{
    private readonly IAzuraCastApiService _apiService = apiService;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    public Task RunAsync(IJobExecutionContext<object?> context, CancellationToken token)
    {
        ArgumentNullException.ThrowIfNull(context);

        return RunCoreAsync(context);
    }

    [SuppressMessage("Style", "RUL0013:A catch names the exceptions that it handles", Justification = "A job is the top of its operation, so nobody further up can still report the failure (2026-12-28).")]
    private async Task RunCoreAsync(IJobExecutionContext<object?> context)
    {
        try
        {
            switch (context.Parameter)
            {
                // A job for one instance or station ends here, also when that instance is offline.
                case AzuraCastEntity azuraCast:
                    if (azuraCast.IsOnline)
                        await _apiService.CheckForApiPermissionsAsync(azuraCast);

                    return;

                case AzuraCastStationEntity station:
                    if (station.AzuraCast.IsOnline)
                        await _apiService.CheckForApiPermissionsAsync(station);

                    return;

                default:
                    break;
            }

            // Preferences needed to send messages to the guilds channel.
            // Stations needed to check the api permissions.
            IReadOnlyList<AzuraCastEntity> azuraCasts = await _dbActions.ReadAzuraCastsAsync(AzuraCastIncludes.Preferences | AzuraCastIncludes.Stations);
            if (azuraCasts.Count is 0)
                return;

            IEnumerable<AzuraCastEntity> azuraCastsToCheck = azuraCasts.Where(static a => a.IsOnline);
            await Task.WhenAll(azuraCastsToCheck.Select(_apiService.CheckForApiPermissionsAsync));
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
