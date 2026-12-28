using System;
using System.Collections.Generic;
using System.Runtime.CompilerServices;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.Interfaces;
using AzzyBot.Data.Services.Interfaces;

using DSharpPlus;
using DSharpPlus.Entities;

using NCronJob;

namespace AzzyBot.Bot.Services.CronJobs;

public sealed class DatabaseCleaningJob(IDbMaintenance dbMaintenance, IDiscordBotService botService, DiscordClient discordClient) : IJob
{
    private readonly IDbMaintenance _dbMaintenance = dbMaintenance;
    private readonly IDiscordBotService _botService = botService;
    private readonly DiscordClient _discordClient = discordClient;

    public async Task RunAsync(IJobExecutionContext context, CancellationToken token)
    {
        try
        {
            IAsyncEnumerable<DiscordGuild> guilds = ReadAllGuildsAsync(after => _discordClient.GetGuildsAfterAsync(after, cancellationToken: token), token);

            await _dbMaintenance.CleanupLeftoverGuildsAsync(guilds);
        }
        catch (Exception ex) when (ex is not OperationCanceledException or TaskCanceledException)
        {
            await _botService.LogExceptionAsync(ex, DateTimeOffset.Now);
        }
    }

    /// <summary>
    /// Reads all servers of the bot, page after page, until a page is empty.
    /// </summary>
    /// <remarks>
    /// The clean-up deletes every server that is missing here. DSharpPlus reads only one page of 200 servers, and none without an exception when it is cancelled.
    /// </remarks>
    /// <param name="readPageAfter">Reads the servers whose id is higher than the given one, in the order of their ids.</param>
    /// <param name="cancellationToken">Ends the reading with an <see cref="OperationCanceledException"/>.</param>
    private static async IAsyncEnumerable<DiscordGuild> ReadAllGuildsAsync(Func<ulong, IAsyncEnumerable<DiscordGuild>> readPageAfter, [EnumeratorCancellation] CancellationToken cancellationToken)
    {
        ulong lastId = 0;
        bool isPageEmpty;
        do
        {
            isPageEmpty = true;
            await foreach (DiscordGuild guild in readPageAfter(lastId))
            {
                isPageEmpty = false;
                lastId = guild.Id;

                yield return guild;
            }

            cancellationToken.ThrowIfCancellationRequested();
        }
        while (!isPageEmpty);
    }
}
