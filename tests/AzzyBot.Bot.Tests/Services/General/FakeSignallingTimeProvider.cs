using System;
using System.Threading;
using System.Threading.Channels;
using System.Threading.Tasks;

using Microsoft.Extensions.Time.Testing;

namespace AzzyBot.Bot.Tests.Services.General;

/// <summary>
/// A <see cref="FakeTimeProvider"/> that reports the due time of every timer it creates, so that a test knows when code is waiting.
/// </summary>
public sealed class FakeSignallingTimeProvider : FakeTimeProvider
{
    private readonly Channel<TimeSpan> _dueTimes;

    public FakeSignallingTimeProvider(in DateTimeOffset start)
        : base(start)
    {
        BoundedChannelOptions options = new(16) { FullMode = BoundedChannelFullMode.Wait };
        _dueTimes = Channel.CreateBounded<TimeSpan>(options);
    }

    public override ITimer CreateTimer(TimerCallback callback, object? state, TimeSpan dueTime, TimeSpan period)
    {
        // The timer exists before the signal, so that a test never advances the clock ahead of it.
        ITimer timer = base.CreateTimer(callback, state, dueTime, period);
        if (!_dueTimes.Writer.TryWrite(dueTime))
            throw new InvalidOperationException("Nobody reads the due times of the timers.");

        return timer;
    }

    public async Task<TimeSpan> NextTimerDueTimeAsync()
    {
        using CancellationTokenSource limit = CancellationTokenSource.CreateLinkedTokenSource(Xunit.TestContext.Current.CancellationToken);
        limit.CancelAfter(TimeSpan.FromSeconds(10));

        return await _dueTimes.Reader.ReadAsync(limit.Token);
    }
}
