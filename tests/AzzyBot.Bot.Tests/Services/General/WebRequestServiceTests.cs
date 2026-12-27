using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.General;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Testing;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.General;

public sealed class WebRequestServiceTests
{
    private static readonly Uri Url = new("https://example.com/api");
    private static readonly DateTimeOffset Start = new(2026, 12, 16, 12, 0, 0, TimeSpan.Zero);
    private readonly FakeSignallingTimeProvider _mockTime = new(in Start);
    private readonly FakeLogger<WebRequestService> _mockLogger = new();

    private static FakeResponse Ok()
        => new(HttpStatusCode.OK);

    private static FakeResponse TooManyRequests(RetryConditionHeaderValue? retryAfter = null)
        => new(HttpStatusCode.TooManyRequests, retryAfter);

    private static IEnumerable<FakeResponse> RateLimited(int times)
        => Enumerable.Repeat(TooManyRequests(), times);

    private static async Task<string?> WithLimitAsync(Task<string?> request)
        => await request.WaitAsync(TimeSpan.FromSeconds(10), TestContext.Current.CancellationToken);

    private WebRequestService CreateService(FakeHttpMessageHandler handler)
    {
        FakeHttpClientFactory stubFactory = new(handler);

        return new(stubFactory, _mockLogger, _mockTime);
    }

    private async Task<IReadOnlyList<double>> AdvanceThroughWaitsAsync(int count)
    {
        List<double> seconds = [];
        for (int i = 0; i < count; i++)
        {
            TimeSpan wait = await _mockTime.NextTimerDueTimeAsync();
            seconds.Add(wait.TotalSeconds);
            _mockTime.Advance(wait);
        }

        return seconds;
    }

    [Fact]
    public async Task AnOkResponseIsReturnedWithoutWaitingAsync()
    {
        using FakeHttpMessageHandler mockHandler = new([Ok()]);

        string? content = await WithLimitAsync(CreateService(mockHandler).GetWebAsync(Url));

        Assert.Equal("content", content);
        Assert.Equal(1, mockHandler.RequestCount);
    }

    [Fact]
    public async Task AClientErrorGivesNullAsync()
    {
        using FakeHttpMessageHandler stubHandler = new([new(HttpStatusCode.NotFound)]);

        Assert.Null(await WithLimitAsync(CreateService(stubHandler).GetWebAsync(Url)));
    }

    [Fact]
    public async Task AServerErrorThrowsWithItsStatusAsync()
    {
        using FakeHttpMessageHandler stubHandler = new([new(HttpStatusCode.BadGateway)]);

        HttpRequestException exception = await Assert.ThrowsAsync<HttpRequestException>(async () => await WithLimitAsync(CreateService(stubHandler).GetWebAsync(Url)));

        Assert.Equal(HttpStatusCode.BadGateway, exception.StatusCode);
    }

    [Fact]
    public async Task ARetryAfterDeltaWaitsExactlyThatLongAsync()
    {
        using FakeHttpMessageHandler mockHandler = new([TooManyRequests(new(TimeSpan.FromSeconds(5))), Ok()]);
        Task<string?> request = CreateService(mockHandler).GetWebAsync(Url);

        Assert.Equal(TimeSpan.FromSeconds(5), await _mockTime.NextTimerDueTimeAsync());
        _mockTime.Advance(TimeSpan.FromSeconds(5) - TimeSpan.FromMilliseconds(1));
        Assert.False(request.IsCompleted);
        Assert.Equal(1, mockHandler.RequestCount);

        _mockTime.Advance(TimeSpan.FromMilliseconds(1));

        Assert.Equal("content", await WithLimitAsync(request));
        Assert.Equal(2, mockHandler.RequestCount);
    }

    [Fact]
    public async Task TheRateLimitWarningHoldsTheDelayInSecondsAsync()
    {
        using FakeHttpMessageHandler stubHandler = new([TooManyRequests(new(TimeSpan.FromSeconds(5))), Ok()]);
        Task<string?> request = CreateService(stubHandler).GetWebAsync(Url);

        await AdvanceThroughWaitsAsync(1);
        await WithLimitAsync(request);

        FakeLogRecord warning = Assert.Single(_mockLogger.Collector.GetSnapshot(), static record => record.Level is LogLevel.Warning);
        Assert.Equal("5", warning.GetStructuredStateValue("Time"));
    }

    [Fact]
    public async Task ARetryAfterAboveTheLimitWaitsSixtySecondsAsync()
    {
        using FakeHttpMessageHandler stubHandler = new([TooManyRequests(new(TimeSpan.FromSeconds(120))), Ok()]);
        Task<string?> request = CreateService(stubHandler).GetWebAsync(Url);

        IReadOnlyList<double> seconds = await AdvanceThroughWaitsAsync(1);

        double[] expected = [60];
        Assert.Equal(expected, seconds);
        Assert.Equal("content", await WithLimitAsync(request));
    }

    [Fact]
    public async Task WithoutAHeaderTheDelayDoublesWithEveryRetryAsync()
    {
        using FakeHttpMessageHandler mockHandler = new([.. RateLimited(3), Ok()]);
        Task<string?> request = CreateService(mockHandler).GetWebAsync(Url);

        IReadOnlyList<double> seconds = await AdvanceThroughWaitsAsync(3);

        double[] expected = [1, 2, 4];
        Assert.Equal(expected, seconds);
        Assert.Equal("content", await WithLimitAsync(request));
        Assert.Equal(4, mockHandler.RequestCount);
    }

    [Fact]
    public async Task ARetryAfterDateInTheFutureWaitsUntilThenAsync()
    {
        using FakeHttpMessageHandler stubHandler = new([TooManyRequests(new(Start.AddSeconds(30))), Ok()]);
        Task<string?> request = CreateService(stubHandler).GetWebAsync(Url);

        IReadOnlyList<double> seconds = await AdvanceThroughWaitsAsync(1);

        double[] expected = [30];
        Assert.Equal(expected, seconds);
        Assert.Equal("content", await WithLimitAsync(request));
    }

    [Fact]
    public async Task ARetryAfterDateInThePastRetriesAtOnceAsync()
    {
        using FakeHttpMessageHandler mockHandler = new([TooManyRequests(new(Start.AddSeconds(-10))), Ok()]);

        string? content = await WithLimitAsync(CreateService(mockHandler).GetWebAsync(Url));

        Assert.Equal("content", content);
        Assert.Equal(2, mockHandler.RequestCount);
    }

    [Fact]
    public async Task AfterSevenRetriesTheLastRateLimitedResponseGivesNullAsync()
    {
        using FakeHttpMessageHandler mockHandler = new(RateLimited(8));
        Task<string?> request = CreateService(mockHandler).GetWebAsync(Url);

        IReadOnlyList<double> seconds = await AdvanceThroughWaitsAsync(7);

        double[] expected = [1, 2, 4, 8, 16, 32, 60];
        Assert.Equal(expected, seconds);
        Assert.Null(await WithLimitAsync(request));
        Assert.Equal(8, mockHandler.RequestCount);
    }
}
