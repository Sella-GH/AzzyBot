using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

namespace AzzyBot.Bot.Tests;

/// <summary>
/// Answers a call like the real one does: it does nothing when its token is cancelled.
/// </summary>
public static class FakeStoppedWork
{
    public static Task DoneAsync(IReadOnlyList<object?> args)
    {
        ArgumentNullException.ThrowIfNull(args);

        return ReturnAsync(args, result: true);
    }

    public static Task<T> ReturnAsync<T>(IReadOnlyList<object?> args, T result)
    {
        ArgumentNullException.ThrowIfNull(args);

        CancellationToken cancellationToken = args.OfType<CancellationToken>().Single();
        cancellationToken.ThrowIfCancellationRequested();

        return Task.FromResult(result);
    }
}
