using System.Net.Http;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Tests.Services.General;
using AzzyBot.Core.Services.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using Microsoft.Extensions.Logging.Testing;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

public sealed class AzuraCastPingServiceTests
{
    private readonly IAzuraCastApiService _mockApiService = DispatchProxy.Create<IAzuraCastApiService, FakeUnreachableAzuraCastApiService>();
    private readonly IDbActions _mockDbActions = DispatchProxy.Create<IDbActions, FakePingDbActions>();
    private readonly IDiscordBotService _mockBotService = DispatchProxy.Create<IDiscordBotService, FakeSendingBotService>();

    private FakeUnreachableAzuraCastApiService ApiService
        => Assert.IsType<FakeUnreachableAzuraCastApiService>(_mockApiService, exactMatch: false);

    private FakeSendingBotService Sent
        => Assert.IsType<FakeSendingBotService>(_mockBotService, exactMatch: false);

    [Fact]
    public async Task APingThatTheGuardRefusedSaysWhyTheInstanceCountsAsDownAsync()
    {
        // The HTTP client wraps what stops a connection into an exception of its own.
        ApiService.Failure = new HttpRequestException("The connection failed.", PrivateHostException.ForHost("azuracast.lan"));
        AzuraCastEntity azuraCast = new() { BaseUrl = Crypto.Encrypt("http://azuracast.lan/"), Guild = new() { UniqueId = 1 } };
        azuraCast.Preferences.OutagesChannelId = 2;
        AzuraCastPingService service = new(new FakeLogger<AzuraCastPingService>(), _mockApiService, _mockDbActions, _mockBotService);

        await service.PingInstanceAsync(azuraCast);

        Assert.Equal("AzuraCast instance **http://azuracast.lan/** counts as **down**, because the address of `azuracast.lan` is not public and I do not connect to it. If your AzuraCast installation runs in the same network as the bot, the operator of the bot has to allow it with `AllowedPrivateHosts` in the settings file and restart the bot.", Assert.Single(Sent.Messages));
    }
}
