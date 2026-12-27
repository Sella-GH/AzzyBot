using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Structs.General;
using AzzyBot.Data.Entities;

using Microsoft.Extensions.Logging;

using NCronJob;

namespace AzzyBot.Bot.CronJobs.General;

public sealed class AzzyBotInactiveGuildJob(ILogger<AzzyBotInactiveGuildJob> logger, ICoreService coreService, IDiscordBotService botService) : IJob
{
    private readonly ILogger<AzzyBotInactiveGuildJob> _logger = logger;
    private readonly ICoreService _coreService = coreService;
    private readonly IDiscordBotService _botService = botService;

    public async Task RunAsync(IJobExecutionContext context, CancellationToken token)
    {
        _logger.DatabaseUnusedGuildsStart();

        try
        {
            IReadOnlyDictionary<GuildEntity, AzzyInactiveGuildStruct> unusedGuilds = await _coreService.CheckUnusedGuildsAsync();
            if (unusedGuilds.Count is 0)
                return;

            Dictionary<GuildEntity, AzzyInactiveGuildStruct> deletionGuilds = unusedGuilds
                .Where(static g => g.Key.ReminderLeaveDate != DateTimeOffset.MinValue && g.Key.ReminderLeaveDate <= DateTimeOffset.UtcNow)
                .ToDictionary(static kv => kv.Key, static kv => kv.Value);

            if (deletionGuilds.Count is not 0)
                await _coreService.DeleteUnusedGuildsAsync(deletionGuilds);

            Dictionary<GuildEntity, AzzyInactiveGuildStruct> reminderGuilds = unusedGuilds.Except(deletionGuilds).ToDictionary(static kv => kv.Key, static kv => kv.Value);
            if (reminderGuilds.Count is not 0)
                await _coreService.NotifyUnusedGuildsAsync(reminderGuilds);

            _logger.DatabaseUnusedGuildsComplete(unusedGuilds.Count, deletionGuilds.Count, reminderGuilds.Count);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            await _botService.LogExceptionAsync(ex, DateTimeOffset.Now);
        }
    }
}
