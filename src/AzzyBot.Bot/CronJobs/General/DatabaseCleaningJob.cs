using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.Discord;
using AzzyBot.Data.Services.General;

using DSharpPlus;
using DSharpPlus.Entities;

using NCronJob;

namespace AzzyBot.Bot.CronJobs.General;

public sealed class DatabaseCleaningJob(IDbMaintenance dbMaintenance, IDiscordBotService botService, DiscordClient discordClient, TimeProvider timeProvider) : IJob
{
    private readonly IDbMaintenance _dbMaintenance = dbMaintenance;
    private readonly IDiscordBotService _botService = botService;
    private readonly DiscordClient _discordClient = discordClient;
    private readonly TimeProvider _timeProvider = timeProvider;

    [SuppressMessage("Style", "RUL0013:A catch names the exceptions that it handles", Justification = "A job is the top of its operation, so nobody further up can still report the failure (2026-12-28).")]
    public async Task RunAsync(IJobExecutionContext context, CancellationToken token)
    {
        try
        {
            IAsyncEnumerable<DiscordGuild> guilds = _discordClient.GetGuildsAsync(cancellationToken: token);

            await _dbMaintenance.CleanupLeftoverGuildsAsync(guilds);
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
