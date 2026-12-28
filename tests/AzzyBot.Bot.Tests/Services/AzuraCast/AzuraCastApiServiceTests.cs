using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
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
    public async Task ATextOfAUserStaysOnePartOfTheAddressAsync()
    {
        using FakeHttpMessageHandler mockHandler = new(Enumerable.Repeat(new FakeResponse(HttpStatusCode.NotFound), 3));
        AzuraCastApiService service = CreateService(mockHandler);
        AzuraPlaylist playlist = new() { ShortName = "rock&roll#1" };

        await service.GetStationLogAsync(BaseUrl, "key", 7, "../users?all#top", TestContext.Current.CancellationToken);
        await service.GetSystemLogAsync(BaseUrl, "key", "../users?all#top", TestContext.Current.CancellationToken);
        await service.GetSongsInPlaylistAsync(BaseUrl, "key", 7, playlist, TestContext.Current.CancellationToken);

        string[] expected =
        [
            "https://example.com/api/station/7/log/..%2Fusers%3Fall%23top",
            "https://example.com/api/admin/log/..%2Fusers%3Fall%23top",
            "https://example.com/api/station/7/files/list?searchPhrase=playlist:rock%26roll%231"
        ];
        Assert.Equal(expected, mockHandler.Addresses);
    }

    [Fact]
    public async Task AnUnknownPlaylistChangesNothingAsync()
    {
        FakeResponse playlists = new(HttpStatusCode.OK) { Content = """[{"id":1,"name":"Rock","is_enabled":true}]""" };
        using FakeHttpMessageHandler mockHandler = new([playlists]);
        AzuraCastApiService service = CreateService(mockHandler);

        IReadOnlyList<AzuraPlaylistState>? states = await service.SwitchPlaylistsAsync(BaseUrl, "key", 7, 3, removeOld: true, TestContext.Current.CancellationToken);

        Assert.NotNull(states);
        Assert.Empty(states);
        string[] expected = ["https://example.com/api/station/7/playlists"];
        Assert.Equal(expected, mockHandler.Addresses);
    }

    [Fact]
    public async Task TheExportOfAPlaylistIsAskedFromTheInstanceAsync()
    {
        using FakeHttpMessageHandler handler = new([new FakeResponse(HttpStatusCode.NotFound)]);
        AzuraCastApiService service = CreateService(handler);

        await Assert.ThrowsAsync<HttpRequestException>(async () => await service.DownloadPlaylistAsync(BaseUrl, "key", 7, 3, "pls", "no-file", TestContext.Current.CancellationToken));

        string[] expected = ["https://example.com/api/station/7/playlist/3/export/pls"];
        Assert.Equal(expected, handler.Addresses);
    }
}
