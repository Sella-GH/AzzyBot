using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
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

public sealed class AzzyBotInactiveGuildJob(ILogger<AzzyBotInactiveGuildJob> logger, ICoreService coreService, IDiscordBotService botService, TimeProvider timeProvider) : IJob
{
    private readonly ILogger<AzzyBotInactiveGuildJob> _logger = logger;
    private readonly ICoreService _coreService = coreService;
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    [SuppressMessage("Style", "RUL0013:A catch names the exceptions that it handles", Justification = "A job is the top of its operation, so nobody further up can still report the failure (2026-12-28).")]
    public async Task RunAsync(IJobExecutionContext context, CancellationToken token)
    {
        _logger.DatabaseUnusedGuildsStart();

        try
        {
            IReadOnlyDictionary<GuildEntity, AzzyInactiveGuild> unusedGuilds = await _coreService.CheckUnusedGuildsAsync();
            if (unusedGuilds.Count is 0)
                return;

            Dictionary<GuildEntity, AzzyInactiveGuild> deletionGuilds = unusedGuilds
                .Where(g => g.Key.ReminderLeaveDate != DateTimeOffset.MinValue && g.Key.ReminderLeaveDate <= _timeProvider.GetUtcNow())
                .ToDictionary(static pair => pair.Key, static pair => pair.Value);

            if (deletionGuilds.Count is not 0)
                await _coreService.DeleteUnusedGuildsAsync(deletionGuilds);

            Dictionary<GuildEntity, AzzyInactiveGuild> reminderGuilds = unusedGuilds.Except(deletionGuilds).ToDictionary(static pair => pair.Key, static pair => pair.Value);
            if (reminderGuilds.Count is not 0)
                await _coreService.NotifyUnusedGuildsAsync(reminderGuilds);

            _logger.DatabaseUnusedGuildsComplete(unusedGuilds.Count, deletionGuilds.Count, reminderGuilds.Count);
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
