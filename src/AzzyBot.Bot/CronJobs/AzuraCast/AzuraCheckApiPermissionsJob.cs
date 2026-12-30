using System;
using System.Collections.Generic;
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

internal sealed class AzuraCheckApiPermissionsJob(IAzuraCastApiService apiService, IDbActions dbActions, IDiscordBotService botService, TimeProvider timeProvider) : IJob<object?>
{
    private readonly IAzuraCastApiService _apiService = apiService;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    public Task RunAsync(IJobExecutionContext<object?> context, CancellationToken token)
    {
        ArgumentNullException.ThrowIfNull(context);

        return RunCoreAsync(context, token);
    }

    private async Task RunCoreAsync(IJobExecutionContext<object?> context, CancellationToken token)
    {
        try
        {
            switch (context.Parameter)
            {
                // A job for one instance or station ends here, also when that instance is offline.
                case AzuraCastEntity azuraCast:
                    if (azuraCast.IsOnline)
                        await _apiService.CheckForApiPermissionsAsync(azuraCast, token);

                    return;

                case AzuraCastStationEntity station:
                    if (station.AzuraCast.IsOnline)
                        await _apiService.CheckForApiPermissionsAsync(station, token);

                    return;

                default:
                    break;
            }

            // Checks and StationChecks needed to know which endpoints the switched on checks use.
            // Preferences needed to send messages to the guilds channel.
            // Stations needed to check the api permissions.
            IReadOnlyList<AzuraCastEntity> azuraCasts = await _dbActions.ReadAzuraCastsAsync(AzuraCastIncludes.Checks | AzuraCastIncludes.Preferences | AzuraCastIncludes.Stations | AzuraCastIncludes.StationChecks, token);
            if (azuraCasts.Count is 0)
                return;

            IEnumerable<AzuraCastEntity> azuraCastsToCheck = azuraCasts.Where(static a => a.IsOnline);
            await Task.WhenAll(azuraCastsToCheck.Select(async azuraCast => await _apiService.CheckForApiPermissionsAsync(azuraCast, token)));
        }
        catch (Exception exception) when (exception is not OperationCanceledException || !token.IsCancellationRequested)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
