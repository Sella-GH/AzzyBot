using System;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.CronJobs.General;

using Xunit;

namespace AzzyBot.Bot.Tests.CronJobs.General;

public sealed class DatabaseCleaningJobTests
{
    [Fact]
    public async Task EveryPageIsReadUntilOneIsEmptyAsync()
    {
        Dictionary<ulong, ulong[]> pages = new() { [0] = [1, 2], [2] = [3], [3] = [] };

        IReadOnlyList<ulong> read = await ReadAsync(after => pages[after], TestContext.Current.CancellationToken);

        ulong[] expected = [1, 2, 3];
        Assert.Equal(expected, read);
    }

    [Fact]
    public async Task ACancelledReadingThrowsInsteadOfEndingWithFewerEntriesAsync()
    {
        using CancellationTokenSource cancelled = new();
        await cancelled.CancelAsync();

        await Assert.ThrowsAsync<OperationCanceledException>(async () => await ReadAsync(static _ => [], cancelled.Token));
    }

    private static async Task<IReadOnlyList<ulong>> ReadAsync(Func<ulong, ulong[]> readPage, CancellationToken cancellationToken)
    {
        List<ulong> read = [];
        await foreach (ulong id in DatabaseCleaningJob.ReadAllPagesAsync(after => ReadPageAsync(readPage(after)), static id => id, in cancellationToken))
        {
            read.Add(id);
        }

        return read;
    }

    /// <summary>
    /// Ends like a call of DSharpPlus, which throws no exception when it is cancelled.
    /// </summary>
    private static async IAsyncEnumerable<ulong> ReadPageAsync(ulong[] page)
    {
        await Task.Yield();
        foreach (ulong id in page)
        {
            yield return id;
        }
    }
}
