using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Settings;

using Microsoft.Extensions.Logging.Testing;
using Microsoft.Extensions.Options;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.General;

public sealed class PrivateHostGuardTests
{
    private readonly FakeLogger<PrivateHostGuard> _mockLogger = new();
    private readonly IDiscordBotService _mockBotService = DispatchProxy.Create<IDiscordBotService, FakeSendingBotService>();

    private FakeSendingBotService Sent
        => Assert.IsType<FakeSendingBotService>(_mockBotService, exactMatch: false);

    private PrivateHostGuard CreateGuard(IReadOnlyList<string> allowedPrivateHosts)
    {
        AzzyBotSettings settings = new()
        {
            BotToken = "token",
            ServerId = 1,
            ErrorChannelId = 2,
            NotificationChannelId = 3,
            AllowedPrivateHosts = allowedPrivateHosts
        };

        return new(_mockLogger, Options.Create(settings), _mockBotService);
    }

    [Theory]
    [InlineData("10.0.0.5")]
    [InlineData("localhost")]
    public async Task AHostWithAPrivateAddressIsRefusedAsync(string host)
    {
        PrivateHostGuard guard = CreateGuard(["10.0.0.6"]);

        PrivateHostException exception = await Assert.ThrowsAsync<PrivateHostException>(async () => await guard.ResolveAsync(host, TestContext.Current.CancellationToken));

        Assert.Equal(host, exception.Host);
    }

    [Theory]
    [InlineData("localhost", "LocalHost.", "10.0.0.5")]
    [InlineData("localhost", "127.0.0.1", "::1")]
    [InlineData("::ffff:10.0.0.5", "10.0.0.5", "10.0.0.6")]
    public async Task AListedNameOrAddressIsAllowedAsync(string host, string firstEntry, string secondEntry)
    {
        PrivateHostGuard guard = CreateGuard([firstEntry, secondEntry]);

        IReadOnlyList<IPAddress> addresses = await guard.ResolveAsync(host, TestContext.Current.CancellationToken);

        Assert.NotEmpty(addresses);
    }

    [Fact]
    public async Task ARefusedHostIsReportedOnceAsync()
    {
        PrivateHostGuard guard = CreateGuard([]);

        await Assert.ThrowsAsync<PrivateHostException>(async () => await guard.ResolveAsync("10.0.0.5", TestContext.Current.CancellationToken));
        await Assert.ThrowsAsync<PrivateHostException>(async () => await guard.ResolveAsync("10.0.0.5", TestContext.Current.CancellationToken));
        await Assert.ThrowsAsync<PrivateHostException>(async () => await guard.ResolveAsync("10.0.0.6", TestContext.Current.CancellationToken));

        Assert.Equal(2, Sent.Messages.Count);
        Assert.Equal(2, _mockLogger.Collector.Count);
    }

    [Fact]
    public async Task TheLimitOfReportedHostsCountsOnlyForTheChannelAsync()
    {
        PrivateHostGuard guard = CreateGuard([]);
        IEnumerable<string> hosts = Enumerable.Range(1, 26).Select(static number => string.Create(CultureInfo.InvariantCulture, $"10.0.0.{number}"));

        await Task.WhenAll(hosts.Select(async host => await Assert.ThrowsAsync<PrivateHostException>(async () => await guard.ResolveAsync(host, TestContext.Current.CancellationToken))));

        Assert.Equal(25, Sent.Messages.Count);
        Assert.Equal(26, _mockLogger.Collector.Count);
    }
}
