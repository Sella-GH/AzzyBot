using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Sockets;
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
    [InlineData("::1")]
    [InlineData("10.0.0.6")]
    public async Task ANameWithAnAddressThatIsNotAllowedIsRefusedAsync(string entry)
    {
        // The name has the address 127.0.0.1 too.
        PrivateHostGuard guard = CreateGuard([entry]);

        PrivateHostException exception = await Assert.ThrowsAsync<PrivateHostException>(async () => await guard.ResolveAsync("localhost", cancellationToken: TestContext.Current.CancellationToken));

        Assert.Equal("localhost", exception.Host);
    }

    [Theory]
    [InlineData("localhost", "LocalHost.", "10.0.0.5")]
    [InlineData("localhost", "127.0.0.1", "::1")]
    [InlineData("::ffff:10.0.0.5", "10.0.0.5", "10.0.0.6")]
    public async Task AListedNameOrAddressIsAllowedAsync(string host, string firstEntry, string secondEntry)
    {
        PrivateHostGuard guard = CreateGuard([firstEntry, secondEntry]);

        IReadOnlyList<IPAddress> addresses = await guard.ResolveAsync(host, cancellationToken: TestContext.Current.CancellationToken);

        Assert.NotEmpty(addresses);
    }

    [Fact]
    public async Task A6To4AddressNeedsItsEntryAlsoAroundAPublicAddressAsync()
    {
        // The address holds the public IPv4 address 93.184.215.14.
        const string Address = "2002:5db8:d70e::1";
        PrivateHostGuard strictGuard = CreateGuard([]);
        PrivateHostGuard allowingGuard = CreateGuard([Address]);

        await Assert.ThrowsAsync<PrivateHostException>(async () => await strictGuard.ResolveAsync(Address, cancellationToken: TestContext.Current.CancellationToken));
        IReadOnlyList<IPAddress> addresses = await allowingGuard.ResolveAsync(Address, cancellationToken: TestContext.Current.CancellationToken);

        Assert.Equal(IPAddress.Parse(Address), Assert.Single(addresses));
    }

    [Fact]
    public async Task AnAllowedHostAnswersOverTheCheckedConnectionAsync()
    {
        PrivateHostGuard guard = CreateGuard(["127.0.0.1"]);
        using TcpListener listener = new(IPAddress.Loopback, 0);
        listener.Start();
        using SocketsHttpHandler handler = new() { ConnectCallback = guard.ConnectAsync, UseProxy = false };
        using HttpClient client = new(handler);

        Task<string> request = client.GetStringAsync(new Uri($"http://{listener.LocalEndpoint}/"), TestContext.Current.CancellationToken);
        using TcpClient server = await listener.AcceptTcpClientAsync(TestContext.Current.CancellationToken);
        await server.GetStream().WriteAsync("HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok"u8.ToArray(), TestContext.Current.CancellationToken);

        Assert.Equal("ok", await request);
    }

    [Fact]
    public async Task ARefusedHostIsReportedOnceAsync()
    {
        PrivateHostGuard guard = CreateGuard([]);

        await Assert.ThrowsAsync<PrivateHostException>(async () => await guard.ResolveAsync("10.0.0.5", cancellationToken: TestContext.Current.CancellationToken));
        await Assert.ThrowsAsync<PrivateHostException>(async () => await guard.ResolveAsync("10.0.0.5", cancellationToken: TestContext.Current.CancellationToken));
        await Assert.ThrowsAsync<PrivateHostException>(async () => await guard.ResolveAsync("10.0.0.6", cancellationToken: TestContext.Current.CancellationToken));

        Assert.Equal(2, Sent.Messages.Count);
        Assert.Equal(2, _mockLogger.Collector.Count);
    }

    [Fact]
    public async Task TheLimitOfReportedHostsCountsOnlyForTheChannelAsync()
    {
        PrivateHostGuard guard = CreateGuard([]);
        IEnumerable<string> hosts = Enumerable.Range(1, 26).Select(static number => string.Create(CultureInfo.InvariantCulture, $"10.0.0.{number}"));

        await Task.WhenAll(hosts.Select(async host => await Assert.ThrowsAsync<PrivateHostException>(async () => await guard.ResolveAsync(host, cancellationToken: TestContext.Current.CancellationToken))));

        Assert.Equal(25, Sent.Messages.Count);
        Assert.Equal(26, _mockLogger.Collector.Count);
    }
}
