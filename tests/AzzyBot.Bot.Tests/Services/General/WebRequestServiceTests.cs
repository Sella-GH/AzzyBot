using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Settings;
using AzzyBot.Bot.Tests.Services.AzuraCast;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Testing;
using Microsoft.Extensions.Options;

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
        => await request.WaitAsync(TimeSpan.FromSeconds(10), TimeProvider.System, TestContext.Current.CancellationToken);

    private WebRequestService CreateService(FakeHttpMessageHandler handler, IPrivateHostGuard? guard = null)
    {
        FakeHttpClientFactory stubFactory = new(handler);

        return new(stubFactory, _mockLogger, _mockTime, guard ?? DispatchProxy.Create<IPrivateHostGuard, FakeUnusedService>());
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
    public async Task NoRequestMayChangeToHttp3Async()
    {
        using FakeHttpMessageHandler mockHandler = new([Ok()]);

        await WithLimitAsync(CreateService(mockHandler).GetWebAsync(Url));

        Assert.Equal(HttpVersion.Version20, mockHandler.LastRequest?.Version);
        Assert.Equal(HttpVersionPolicy.RequestVersionOrLower, mockHandler.LastRequest?.VersionPolicy);
    }

    [Fact]
    public async Task ThePingAsksTheGuardAboutItsHostAsync()
    {
        using FakeHttpMessageHandler stubHandler = new([]);
        AzzyBotSettings settings = new() { BotToken = "token", ServerId = 1, ErrorChannelId = 2, NotificationChannelId = 0 };
        PrivateHostGuard guard = new(new FakeLogger<PrivateHostGuard>(), Options.Create(settings), DispatchProxy.Create<IDiscordBotService, FakeUnusedService>());
        WebRequestService service = CreateService(stubHandler, guard);

        await Assert.ThrowsAsync<PrivateHostException>(async () => await service.GetPingAsync(new("http://127.0.0.1/")));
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

    [Theory]
    [InlineData("5", 5)]
    [InlineData("120", 60)]
    [InlineData("Wed, 16 Dec 2026 12:00:30 GMT", 30)]
    public async Task ARetryAfterHeaderSetsTheWaitUpToALimitAsync(string retryAfter, int expectedSeconds)
    {
        using FakeHttpMessageHandler mockHandler = new([TooManyRequests(RetryConditionHeaderValue.Parse(retryAfter)), Ok()]);
        Task<string?> request = CreateService(mockHandler).GetWebAsync(Url);

        IReadOnlyList<double> seconds = await AdvanceThroughWaitsAsync(1);

        Assert.Equal(expectedSeconds, Assert.Single(seconds));
        Assert.Equal("content", await WithLimitAsync(request));
        Assert.Equal(2, mockHandler.RequestCount);
        FakeLogRecord warning = Assert.Single(_mockLogger.Collector.GetSnapshot(), static record => record.Level is LogLevel.Warning);
        Assert.Equal(expectedSeconds.ToString(CultureInfo.InvariantCulture), warning.GetStructuredStateValue("Time"));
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
