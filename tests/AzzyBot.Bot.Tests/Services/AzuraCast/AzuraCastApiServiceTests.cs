using System;
using System.Net;
using System.Net.Http;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Tests.Services.General;

using Microsoft.Extensions.Logging.Testing;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

public sealed class AzuraCastApiServiceTests
{
    private static readonly Uri BaseUrl = new("https://example.com/");

    private static AzuraCastApiService CreateService(FakeHttpMessageHandler handler)
    {
        WebRequestService webService = new(new FakeHttpClientFactory(handler), new FakeLogger<WebRequestService>(), TimeProvider.System, DispatchProxy.Create<IPrivateHostGuard, FakeUnusedService>());

        return new(new FakeLogger<AzuraCastApiService>(), DispatchProxy.Create<IDiscordBotService, FakeUnusedService>(), webService, TimeProvider.System);
    }

    [Fact]
    public async Task TheExportOfAPlaylistIsAskedFromTheInstanceAsync()
    {
        using FakeHttpMessageHandler handler = new([new FakeResponse(HttpStatusCode.NotFound)]);
        AzuraCastApiService service = CreateService(handler);

        await Assert.ThrowsAsync<HttpRequestException>(async () => await service.DownloadPlaylistAsync(BaseUrl, "key", 7, 3, "pls", "no-file"));

        string[] expected = ["https://example.com/api/station/7/playlist/3/export/pls"];
        Assert.Equal(expected, handler.Addresses);
    }
}
