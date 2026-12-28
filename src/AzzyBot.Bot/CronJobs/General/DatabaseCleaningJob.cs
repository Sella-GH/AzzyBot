using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Runtime.CompilerServices;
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
            IAsyncEnumerable<DiscordGuild> guilds = ReadAllPagesAsync(after => _discordClient.GetGuildsAfterAsync(after, cancellationToken: token), static g => g.Id, in token);

            await _dbMaintenance.CleanupLeftoverGuildsAsync(guilds);
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }

    /// <summary>
    /// Reads page after page until one is empty, so that the clean-up sees every server.
    /// </summary>
    /// <remarks>
    /// The clean-up deletes every server that it does not see. A call of DSharpPlus ends after one page of 200 servers,
    /// and a cancelled one gives an empty page without an exception.
    /// </remarks>
    /// <typeparam name="T">The type of an entry.</typeparam>
    /// <param name="readPageAfter">Reads the entries whose id is higher than the given one, in the order of their ids.</param>
    /// <param name="readId">Reads the id of an entry.</param>
    /// <param name="cancellationToken">Ends the reading with an <see cref="System.OperationCanceledException"/>.</param>
    public static IAsyncEnumerable<T> ReadAllPagesAsync<T>(Func<ulong, IAsyncEnumerable<T>> readPageAfter, Func<T, ulong> readId, in CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(readPageAfter);
        ArgumentNullException.ThrowIfNull(readId);

        return ReadAllPagesCoreAsync(readPageAfter, readId, cancellationToken);
    }

    private static async IAsyncEnumerable<T> ReadAllPagesCoreAsync<T>(Func<ulong, IAsyncEnumerable<T>> readPageAfter, Func<T, ulong> readId, [EnumeratorCancellation] CancellationToken cancellationToken)
    {
        ulong lastId = 0;
        bool isPageEmpty;
        do
        {
            isPageEmpty = true;
            await foreach (T entry in readPageAfter(lastId).WithCancellation(cancellationToken))
            {
                isPageEmpty = false;
                lastId = readId(entry);

                yield return entry;
            }

            cancellationToken.ThrowIfCancellationRequested();
        }
        while (!isPageEmpty);
    }
}
