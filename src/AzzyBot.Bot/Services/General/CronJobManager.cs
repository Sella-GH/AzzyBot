using System;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.CronJobs.AzuraCast;
using AzzyBot.Bot.CronJobs.General;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Structs.General;
using AzzyBot.Data.Entities;

using DSharpPlus.Entities;

using NCronJob;

namespace AzzyBot.Bot.Services.General;

public sealed class CronJobManager(IInstantJobRegistry jobRegistry, IDiscordBotService botService) : ICronJobManager
{
    private readonly IInstantJobRegistry _jobRegistry = jobRegistry;
    private readonly IDiscordBotService _botService = botService;

    public void RunAzuraCheckApiPermissionsJob(AzuraCastEntity azuraCast)
        => _jobRegistry.RunInstantJob<AzuraCheckApiPermissionsJob>(azuraCast);

    public void RunAzuraCheckApiPermissionsJob(AzuraCastStationEntity station)
        => _jobRegistry.RunInstantJob<AzuraCheckApiPermissionsJob>(station);

    public void RunAzuraCheckFileChangesJob(AzuraCastEntity azuraCast)
        => _jobRegistry.RunInstantJob<AzuraCheckFileChangesJob>(azuraCast);

    public void RunAzuraCheckFileChangesJob(AzuraCastStationEntity station)
        => _jobRegistry.RunInstantJob<AzuraCheckFileChangesJob>(station);

    public void RunAzuraCheckUpdatesJob(AzuraCastEntity azuraCast)
        => _jobRegistry.RunInstantJob<AzuraCheckUpdatesJob>(azuraCast);

    public void RunAzuraRequestJob(AzuraCustomQueueItemModel queueItem)
        => _jobRegistry.RunInstantJob<AzuraRequestJob>(queueItem);

    public void RunAzuraStatusPingJob(AzuraCastEntity azuraCast)
        => _jobRegistry.RunInstantJob<AzuraStatusPingJob>(azuraCast);

    public void RunAzzyBotCheckPermissionsJob(DiscordGuild guild, ReadOnlySpan<ulong> guildIds)
    {
        AzzyCheckPermissionsStruct parameter = new()
        {
            DiscordGuild = guild,
            DiscordGuildIds = [.. guildIds]
        };

        _jobRegistry.RunInstantJob<AzzyBotCheckPermissionsJob>(parameter);
    }

    public void RunAzzyBotCheckPermissionsJob(GuildEntity guild)
    {
        AzzyCheckPermissionsStruct parameter = new()
        {
            GuildEntity = guild
        };

        _jobRegistry.RunInstantJob<AzzyBotCheckPermissionsJob>(parameter);
    }

    public void RunAzzyBotInactiveGuildJob()
        => _jobRegistry.RunInstantJob<AzzyBotInactiveGuildJob>();

    public async Task<bool> TryHandleAsync(IJobExecutionContext jobExecutionContext, Exception exception, CancellationToken cancellationToken)
    {
        await _botService.LogExceptionAsync(exception, DateTimeOffset.Now);

        return true;
    }
}
