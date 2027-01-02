using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Settings;
using AzzyBot.Bot.Tests.Services.AzuraCast;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Testing;
using Microsoft.Extensions.Options;

using SharedCode.Testing;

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

    private WebRequestService CreateService(FakeHttpHandler handler, IPrivateHostGuard? guard = null)
    {
        FakeHttpClientFactory stubFactory = new(handler);

        return new(stubFactory, _mockLogger, _mockTime, guard ?? DispatchProxy.Create<IPrivateHostGuard, FakeUnusedService>());
    }

    private static PrivateHostGuard CreateGuard(IReadOnlyList<string> allowedPrivateHosts)
    {
        AzzyBotSettings settings = new() { BotToken = "token", ServerId = 1, ErrorChannelId = 2, NotificationChannelId = 3, AllowedPrivateHosts = allowedPrivateHosts };

        return new(new FakeLogger<PrivateHostGuard>(), Options.Create(settings), DispatchProxy.Create<IDiscordBotService, FakeSendingBotService>());
    }

    private static async Task CallAsync(WebRequestService service, string method, CancellationToken cancellationToken)
    {
        Dictionary<string, string> headers = [with(StringComparer.Ordinal)];
        Task call = method switch
        {
            nameof(WebRequestService.CheckForApiPermissionsAsync) => service.CheckForApiPermissionsAsync([Url], headers, cancellationToken),
            nameof(WebRequestService.DeleteAsync) => service.DeleteAsync(Url, cancellationToken: cancellationToken),
            nameof(WebRequestService.DownloadAsync) => service.DownloadAsync(Url, "download", cancellationToken: cancellationToken),
            nameof(WebRequestService.GetIpAddressesAsync) => service.GetIpAddressesAsync(cancellationToken),
            nameof(WebRequestService.GetPingAsync) => service.GetPingAsync(new("https://127.0.0.1/"), cancellationToken),
            nameof(WebRequestService.GetWebAsync) => service.GetWebAsync(Url, cancellationToken: cancellationToken),
            nameof(WebRequestService.PostWebAsync) => service.PostWebAsync(Url, cancellationToken: cancellationToken),
            nameof(WebRequestService.PutWebAsync) => service.PutWebAsync(Url, cancellationToken: cancellationToken),
            nameof(WebRequestService.UploadAsync) => service.UploadAsync(Url, "file", "name", "path", cancellationToken: cancellationToken),
            _ => throw new ArgumentOutOfRangeException(nameof(method), method, message: null)
        };

        await call;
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

    [Theory]
    [InlineData(nameof(WebRequestService.CheckForApiPermissionsAsync))]
    [InlineData(nameof(WebRequestService.DeleteAsync))]
    [InlineData(nameof(WebRequestService.DownloadAsync))]
    [InlineData(nameof(WebRequestService.GetIpAddressesAsync))]
    [InlineData(nameof(WebRequestService.GetPingAsync))]
    [InlineData(nameof(WebRequestService.GetWebAsync))]
    [InlineData(nameof(WebRequestService.PostWebAsync))]
    [InlineData(nameof(WebRequestService.PutWebAsync))]
    [InlineData(nameof(WebRequestService.UploadAsync))]
    public async Task ACancelledRequestEndsWithoutAFailureInTheLogAsync(string method)
    {
        using FakeHttpHandler stubHandler = FakeResponseSequence.Answering([new(HttpStatusCode.OK), new(HttpStatusCode.OK)]);
        using CancellationTokenSource stop = new();
        await stop.CancelAsync();
        WebRequestService service = CreateService(stubHandler, CreateGuard(["127.0.0.1"]));

        await Assert.ThrowsAnyAsync<OperationCanceledException>(async () => await CallAsync(service, method, stop.Token));

        Assert.DoesNotContain(_mockLogger.Collector.GetSnapshot(), static record => record.Level is >= LogLevel.Warning);
    }

    [Fact]
    public async Task OnlyARefusedKeyCountsAsAMissingPermissionAsync()
    {
        FakeResponse lost = new(default) { Failure = new HttpRequestException("The connection was lost.") };
        FakeResponse late = new(default) { Failure = new TaskCanceledException() };
        using FakeHttpHandler stubHandler = FakeResponseSequence.Answering([new(HttpStatusCode.InternalServerError), new(HttpStatusCode.NotFound), lost, late, new(HttpStatusCode.Unauthorized), new(HttpStatusCode.Forbidden), Ok()]);
        string[] names = ["error", "not-found", "lost", "late", "unauthorised", "forbidden", "allowed"];
        Uri[] urls = [.. names.Select(static name => new Uri(Url, name))];
        Dictionary<string, string> headers = [with(StringComparer.Ordinal)];

        IReadOnlyList<Uri> refused = await CreateService(stubHandler).CheckForApiPermissionsAsync(urls, headers, TestContext.Current.CancellationToken);

        Assert.Equal(urls[4..6], refused);
        FakeLogRecord[] failures = [.. _mockLogger.Collector.GetSnapshot().Where(static record => record.Level is >= LogLevel.Warning)];
        Assert.All(failures, static record => Assert.Equal(LogLevel.Warning, record.Level));
        Assert.Equal(urls[..4].Select(static url => url.ToString()), failures.Select(static record => record.GetStructuredStateValue("Uri")), StringComparer.Ordinal);
    }

    [Fact]
    public async Task NoRequestMayChangeToHttp3Async()
    {
        using FakeHttpHandler mockHandler = FakeResponseSequence.Answering([Ok()]);

        await WithLimitAsync(CreateService(mockHandler).GetWebAsync(Url, cancellationToken: TestContext.Current.CancellationToken));

        HttpSeenRequest request = Assert.Single(mockHandler.Seen);
        Assert.Equal(HttpVersion.Version20, request.Version);
        Assert.Equal(HttpVersionPolicy.RequestVersionOrLower, request.VersionPolicy);
    }

    [Fact]
    public async Task ThePingAsksTheGuardAboutItsHostAsync()
    {
        using FakeHttpHandler stubHandler = FakeResponseSequence.Answering([]);
        WebRequestService service = CreateService(stubHandler, CreateGuard([]));

        await Assert.ThrowsAsync<PrivateHostException>(async () => await service.GetPingAsync(new("http://127.0.0.1/"), TestContext.Current.CancellationToken));
    }

    [Fact]
    public async Task AServerErrorThrowsWithItsStatusAsync()
    {
        using FakeHttpHandler stubHandler = FakeResponseSequence.Answering([new(HttpStatusCode.BadGateway)]);

        HttpRequestException exception = await Assert.ThrowsAsync<HttpRequestException>(async () => await WithLimitAsync(CreateService(stubHandler).GetWebAsync(Url, cancellationToken: TestContext.Current.CancellationToken)));

        Assert.Equal(HttpStatusCode.BadGateway, exception.StatusCode);
    }

    [Theory]
    [InlineData("5", 5)]
    [InlineData("120", 60)]
    [InlineData("Wed, 16 Dec 2026 12:00:30 GMT", 30)]
    public async Task ARetryAfterHeaderSetsTheWaitUpToALimitAsync(string retryAfter, int expectedSeconds)
    {
        using FakeHttpHandler mockHandler = FakeResponseSequence.Answering([TooManyRequests(RetryConditionHeaderValue.Parse(retryAfter)), Ok()]);
        Task<string?> request = CreateService(mockHandler).GetWebAsync(Url, cancellationToken: TestContext.Current.CancellationToken);

        IReadOnlyList<double> seconds = await AdvanceThroughWaitsAsync(1);

        Assert.Equal(expectedSeconds, Assert.Single(seconds));
        Assert.Equal("content", await WithLimitAsync(request));
        Assert.Equal(2, mockHandler.Seen.Count);
        FakeLogRecord warning = Assert.Single(_mockLogger.Collector.GetSnapshot(), static record => record.Level is LogLevel.Warning);
        Assert.Equal(expectedSeconds.ToString(CultureInfo.InvariantCulture), warning.GetStructuredStateValue("Time"));
    }

    [Fact]
    public async Task ARetryAfterDateInThePastRetriesAtOnceAsync()
    {
        using FakeHttpHandler mockHandler = FakeResponseSequence.Answering([TooManyRequests(new(Start.AddSeconds(-10))), Ok()]);

        string? content = await WithLimitAsync(CreateService(mockHandler).GetWebAsync(Url, cancellationToken: TestContext.Current.CancellationToken));

        Assert.Equal("content", content);
        Assert.Equal(2, mockHandler.Seen.Count);
    }

    [Fact]
    public async Task AStopEndsTheWaitForTheNextRetryAsync()
    {
        using CancellationTokenSource stop = new();
        using FakeHttpHandler stubHandler = FakeResponseSequence.Answering([TooManyRequests()]);
        Task<string?> request = CreateService(stubHandler).GetWebAsync(Url, cancellationToken: stop.Token);
        await _mockTime.NextTimerDueTimeAsync();

        await stop.CancelAsync();

        await Assert.ThrowsAnyAsync<OperationCanceledException>(async () => await WithLimitAsync(request));
    }

    [Fact]
    public async Task AfterSevenRetriesTheLastRateLimitedResponseGivesNullAsync()
    {
        using FakeHttpHandler mockHandler = FakeResponseSequence.Answering(RateLimited(8));
        Task<string?> request = CreateService(mockHandler).GetWebAsync(Url, cancellationToken: TestContext.Current.CancellationToken);

        IReadOnlyList<double> seconds = await AdvanceThroughWaitsAsync(7);

        double[] expected = [1, 2, 4, 8, 16, 32, 60];
        Assert.Equal(expected, seconds);
        Assert.Null(await WithLimitAsync(request));
        Assert.Equal(8, mockHandler.Seen.Count);
    }
}
