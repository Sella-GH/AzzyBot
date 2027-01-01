using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Serialization.General;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Tests.Services.General;
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;

using Microsoft.Extensions.Logging.Testing;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

[Collection(nameof(Crypto))]
public sealed class AzuraCastApiServiceTests
{
    private static readonly Uri BaseUrl = new("https://example.com/");

    private const string Marker = "not-for-the-message";

    private static async Task ReadAsync(AzuraCastApiService service, string method, string uploadedFile, CancellationToken cancellationToken)
    {
        Task call = method switch
        {
            nameof(AzuraCastApiService.GetStationAsync) => service.GetStationAsync(BaseUrl, "key", 7, cancellationToken),
            nameof(AzuraCastApiService.GetPlaylistsAsync) => service.GetPlaylistsAsync(BaseUrl, "key", 7, cancellationToken),
            nameof(AzuraCastApiService.UploadFileAsync) => service.UploadFileAsync(BaseUrl, "key", 7, uploadedFile, "song.mp3", "/", JsonSourceGen.Default.AzuraFileDetails, cancellationToken),
            _ => throw new ArgumentOutOfRangeException(nameof(method), method, message: null)
        };

        await call;
    }

    private static AzuraCastApiService CreateService(FakeHttpMessageHandler handler, IDiscordBotService? botService = null)
    {
        WebRequestService webService = new(new FakeHttpClientFactory(handler), new FakeLogger<WebRequestService>(), TimeProvider.System, DispatchProxy.Create<IPrivateHostGuard, FakeUnusedService>());

        return new(new FakeLogger<AzuraCastApiService>(), botService ?? DispatchProxy.Create<IDiscordBotService, FakeUnusedService>(), webService, TimeProvider.System);
    }

    [Theory]
    [InlineData(HttpStatusCode.Forbidden, "/api/admin/updates", 1)]
    [InlineData(HttpStatusCode.InternalServerError, "", 0)]
    public async Task TheNoticeAboutPermissionsNamesOnlyARefusedEndpointAsync(HttpStatusCode updatesStatus, string expectedEndpoints, int expectedMessages)
    {
        using FakeHttpMessageHandler stubHandler = new([new(HttpStatusCode.OK), new(HttpStatusCode.OK), new(HttpStatusCode.OK), new(updatesStatus)]);
        IDiscordBotService mockBot = DispatchProxy.Create<IDiscordBotService, FakeSendingBotService>();
        AzuraCastEntity azuraCast = new()
        {
            BaseUrl = Crypto.Encrypt("https://example.com/"),
            AdminApiKey = Crypto.Encrypt("key"),
            Checks = new() { Updates = true },
            Preferences = new() { NotificationChannelId = 5 }
        };

        await CreateService(stubHandler, mockBot).CheckForApiPermissionsAsync(azuraCast, TestContext.Current.CancellationToken);

        IList<string> messages = Assert.IsType<FakeSendingBotService>(mockBot, exactMatch: false).Messages;
        IEnumerable<string> endpoints = messages.SelectMany(static message => message.Split(Environment.NewLine)).Where(static line => line.StartsWith("/api/", StringComparison.Ordinal));
        Assert.Equal(expectedEndpoints, string.Join(' ', endpoints));
        Assert.Equal(expectedMessages, messages.Count);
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

    [Theory]
    [InlineData(nameof(AzuraCastApiService.GetStationAsync))]
    [InlineData(nameof(AzuraCastApiService.GetPlaylistsAsync))]
    [InlineData(nameof(AzuraCastApiService.UploadFileAsync))]
    public async Task AnAnswerThatCannotBeReadIsNotRepeatedInTheErrorAsync(string method)
    {
        FakeResponse unreadable = new(HttpStatusCode.OK) { Content = Marker };
        using FakeHttpMessageHandler stubHandler = new([unreadable]);
        AzuraCastApiService service = CreateService(stubHandler);
        using TemporaryFolder folder = new();
        string uploadedFile = Path.Join(folder.FullName, "song.mp3");
        await File.WriteAllTextAsync(uploadedFile, "audio", TestContext.Current.CancellationToken);

        InvalidOperationException exception = await Assert.ThrowsAsync<InvalidOperationException>(async () => await ReadAsync(service, method, uploadedFile, TestContext.Current.CancellationToken));

        Assert.DoesNotContain(Marker, exception.Message, StringComparison.Ordinal);
    }

    [Fact]
    public async Task ALocalFileListThatCannotBeReadIsNotRepeatedInTheErrorAsync()
    {
        using FakeHttpMessageHandler stubHandler = new([]);
        AzuraCastApiService service = CreateService(stubHandler);
        Directory.CreateDirectory(service.FilePath);
        await File.WriteAllTextAsync(Path.Join(service.FilePath, "1-9001-9002-9003-files.json"), Marker, TestContext.Current.CancellationToken);

        InvalidOperationException exception = await Assert.ThrowsAsync<InvalidOperationException>(async () => await service.GetFilesLocalAsync(1, 9001, 9002, 9003, TestContext.Current.CancellationToken));

        Assert.DoesNotContain(Marker, exception.Message, StringComparison.Ordinal);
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
