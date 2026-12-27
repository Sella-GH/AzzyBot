using System;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using NCronJob;

namespace AzzyBot.Bot.CronJobs.General;

public sealed class AzzyBotCheckPermissionsJob(IDbActions dbActions, IDiscordBotService botService, TimeProvider timeProvider) : IJob<AzzyPermissionCheck?>
{
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    public Task RunAsync(IJobExecutionContext<AzzyPermissionCheck?> context, CancellationToken token)
    {
        ArgumentNullException.ThrowIfNull(context);

        return RunCoreAsync(context);
    }

    private async Task RunCoreAsync(IJobExecutionContext<AzzyPermissionCheck?> context)
    {
        try
        {
            if (context.Parameter is AzzyPermissionCheck permissionCheck)
            {
                if (permissionCheck.DiscordGuild is not null && permissionCheck.DiscordGuildIds is not null)
                {
                    ulong[] guildIds = [.. permissionCheck.DiscordGuildIds];
                    await _botService.CheckPermissionsAsync(permissionCheck.DiscordGuild, guildIds);
                    return;
                }

                if (permissionCheck.GuildEntity is not null)
                {
                    await _botService.CheckPermissionsAsync(permissionCheck.GuildEntity);
                    return;
                }
            }

            IReadOnlyList<GuildEntity> guilds = await _dbActions.ReadGuildsAsync(GuildIncludes.Everything);
            if (guilds.Count is 0)
                return;

            await _botService.CheckPermissionsAsync(guilds);
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
