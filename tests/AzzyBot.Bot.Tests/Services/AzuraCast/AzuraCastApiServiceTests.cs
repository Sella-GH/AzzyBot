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

using SharedCode.Testing;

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
            nameof(AzuraCastApiService.GetInstanceStatusAsync) => service.GetInstanceStatusAsync(BaseUrl, cancellationToken),
            nameof(AzuraCastApiService.GetNowPlayingAsync) => service.GetNowPlayingAsync(BaseUrl, "key", 7, cancellationToken: cancellationToken),
            nameof(AzuraCastApiService.GetStationHlsMountPointsAsync) => service.GetStationHlsMountPointsAsync(BaseUrl, "key", 7, cancellationToken),
            nameof(AzuraCastApiService.GetStationListenersAsync) => service.GetStationListenersAsync(BaseUrl, "key", 7, cancellationToken),
            nameof(AzuraCastApiService.GetStationsAdminConfigAsync) => service.GetStationsAdminConfigAsync(BaseUrl, "key", cancellationToken),
            nameof(AzuraCastApiService.UploadFileAsync) => service.UploadFileAsync(BaseUrl, "key", 7, uploadedFile, "song.mp3", "/", JsonSourceGen.Default.AzuraFileDetails, cancellationToken),
            _ => throw new ArgumentOutOfRangeException(nameof(method), method, message: null)
        };

        await call;
    }

    private static AzuraCastApiService CreateService(FakeHttpHandler handler, IDiscordBotService? botService = null)
    {
        WebRequestService webService = new(new FakeHttpClientFactory(handler), new FakeLogger<WebRequestService>(), TimeProvider.System, DispatchProxy.Create<IPrivateHostGuard, FakeUnusedService>());

        return new(new FakeLogger<AzuraCastApiService>(), botService ?? DispatchProxy.Create<IDiscordBotService, FakeUnusedService>(), webService, TimeProvider.System);
    }

    private static async Task<string> WriteSongAsync(TemporaryFolder folder, CancellationToken cancellationToken)
    {
        string path = Path.Join(folder.FullName, "song.mp3");
        await File.WriteAllTextAsync(path, "audio", cancellationToken);

        return path;
    }

    [Theory]
    [InlineData(HttpStatusCode.Forbidden, "/api/admin/updates", 1)]
    [InlineData(HttpStatusCode.InternalServerError, "", 0)]
    public async Task TheNoticeAboutPermissionsNamesOnlyARefusedEndpointAsync(HttpStatusCode updatesStatus, string expectedEndpoints, int expectedMessages)
    {
        using FakeHttpHandler stubHandler = FakeResponseSequence.Answering([new(HttpStatusCode.OK), new(HttpStatusCode.OK), new(HttpStatusCode.OK), new(updatesStatus)]);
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

    [Theory]
    [InlineData(HttpStatusCode.Unauthorized)]
    [InlineData(HttpStatusCode.Forbidden)]
    public async Task ARefusedKeyGivesNoAnswerAsync(HttpStatusCode status)
    {
        using FakeHttpHandler stubHandler = FakeResponseSequence.Answering([new(status), new(status)]);
        AzuraCastApiService service = CreateService(stubHandler);

        Assert.Null(await service.GetStationAsync(BaseUrl, "key", 7, TestContext.Current.CancellationToken));
        Assert.Null(await service.GetPlaylistsAsync(BaseUrl, "key", 7, TestContext.Current.CancellationToken));
    }

    [Theory]
    [InlineData(nameof(AzuraCastApiService.GetStationAsync), HttpStatusCode.NotFound, "did not find `/api/station/7`")]
    [InlineData(nameof(AzuraCastApiService.GetPlaylistsAsync), HttpStatusCode.TooManyRequests, "try again later")]
    [InlineData(nameof(AzuraCastApiService.UploadFileAsync), HttpStatusCode.RequestEntityTooLarge, "too large for the server")]
    public async Task AnotherErrorIsNoMissingPermissionAsync(string method, HttpStatusCode status, string expectedText)
    {
        // A date in the past lets the next attempt start at once.
        FakeResponse answer = new(status, new(DateTimeOffset.UnixEpoch));
        using FakeHttpHandler stubHandler = FakeResponseSequence.Answering(Enumerable.Repeat(answer, 8));
        AzuraCastApiService service = CreateService(stubHandler);
        using TemporaryFolder folder = new();
        string uploadedFile = await WriteSongAsync(folder, TestContext.Current.CancellationToken);

        AzuraCastRequestException exception = await Assert.ThrowsAsync<AzuraCastRequestException>(async () => await ReadAsync(service, method, uploadedFile, TestContext.Current.CancellationToken));

        Assert.Equal(status, exception.StatusCode);
        Assert.Contains(expectedText, exception.DescribeForUser(), StringComparison.Ordinal);
    }

    [Theory]
    [InlineData(HttpStatusCode.Unauthorized, null)]
    [InlineData(HttpStatusCode.Forbidden, null)]
    [InlineData(HttpStatusCode.NotFound, typeof(AzuraCastRequestException))]
    [InlineData(HttpStatusCode.BadGateway, typeof(InvalidOperationException))]
    public async Task AnUploadFailsUnlessTheKeyIsRefusedAsync(HttpStatusCode status, Type? expectedFailure)
    {
        using FakeHttpHandler stubHandler = FakeResponseSequence.Answering([new(status)]);
        AzuraCastApiService service = CreateService(stubHandler);
        using TemporaryFolder folder = new();
        string uploadedFile = await WriteSongAsync(folder, TestContext.Current.CancellationToken);

        Exception? failure = await Record.ExceptionAsync(async () => await ReadAsync(service, nameof(AzuraCastApiService.UploadFileAsync), uploadedFile, TestContext.Current.CancellationToken));

        Assert.Equal(expectedFailure, failure?.GetType());
    }

    [Theory]
    [InlineData(nameof(AzuraCastApiService.GetInstanceStatusAsync))]
    [InlineData(nameof(AzuraCastApiService.GetNowPlayingAsync))]
    [InlineData(nameof(AzuraCastApiService.GetStationHlsMountPointsAsync))]
    [InlineData(nameof(AzuraCastApiService.GetStationListenersAsync))]
    [InlineData(nameof(AzuraCastApiService.GetStationsAdminConfigAsync))]
    public async Task AReadWhoseCallerNeedsNoAnswerDoesNotFailAsync(string method)
    {
        using FakeHttpHandler mockHandler = FakeResponseSequence.Answering([new(HttpStatusCode.NotFound)]);

        await ReadAsync(CreateService(mockHandler), method, "no-file", TestContext.Current.CancellationToken);

        Assert.Single(mockHandler.Seen);
    }

    [Fact]
    public async Task ThePermissionCheckOfAMissingStationEndsWithoutAnErrorAsync()
    {
        using FakeHttpHandler mockHandler = FakeResponseSequence.Answering([new(HttpStatusCode.NotFound)]);
        AzuraCastEntity azuraCast = new() { BaseUrl = Crypto.Encrypt("https://example.com/"), AdminApiKey = Crypto.Encrypt("key") };
        AzuraCastStationEntity station = new() { StationId = 7, AzuraCast = azuraCast };

        await CreateService(mockHandler).CheckForApiPermissionsAsync(station, TestContext.Current.CancellationToken);

        Assert.Single(mockHandler.Seen);
    }

    [Fact]
    public async Task ATextOfAUserStaysOnePartOfTheAddressAsync()
    {
        FakeResponse songs = new(HttpStatusCode.OK) { Content = "[]" };
        using FakeHttpHandler mockHandler = FakeResponseSequence.Answering([new(HttpStatusCode.NotFound), new(HttpStatusCode.NotFound), songs]);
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
        Assert.Equal(expected, mockHandler.Seen.Select(static request => request.Uri.AbsoluteUri), StringComparer.Ordinal);
    }

    [Theory]
    [InlineData(nameof(AzuraCastApiService.GetStationAsync))]
    [InlineData(nameof(AzuraCastApiService.GetPlaylistsAsync))]
    [InlineData(nameof(AzuraCastApiService.UploadFileAsync))]
    public async Task AnAnswerThatCannotBeReadIsNotRepeatedInTheErrorAsync(string method)
    {
        FakeResponse unreadable = new(HttpStatusCode.OK) { Content = Marker };
        using FakeHttpHandler stubHandler = FakeResponseSequence.Answering([unreadable]);
        AzuraCastApiService service = CreateService(stubHandler);
        using TemporaryFolder folder = new();
        string uploadedFile = await WriteSongAsync(folder, TestContext.Current.CancellationToken);

        InvalidOperationException exception = await Assert.ThrowsAsync<InvalidOperationException>(async () => await ReadAsync(service, method, uploadedFile, TestContext.Current.CancellationToken));

        Assert.DoesNotContain(Marker, exception.Message, StringComparison.Ordinal);
    }

    [Fact]
    public async Task ALocalFileListThatCannotBeReadIsNotRepeatedInTheErrorAsync()
    {
        using FakeHttpHandler stubHandler = FakeResponseSequence.Answering([]);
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
        using FakeHttpHandler mockHandler = FakeResponseSequence.Answering([playlists]);
        AzuraCastApiService service = CreateService(mockHandler);

        IReadOnlyList<AzuraPlaylistState>? states = await service.SwitchPlaylistsAsync(BaseUrl, "key", 7, 3, removeOld: true, TestContext.Current.CancellationToken);

        Assert.NotNull(states);
        Assert.Empty(states);
        string[] expected = ["https://example.com/api/station/7/playlists"];
        Assert.Equal(expected, mockHandler.Seen.Select(static request => request.Uri.AbsoluteUri), StringComparer.Ordinal);
    }

    [Fact]
    public async Task TheExportOfAPlaylistIsAskedFromTheInstanceAsync()
    {
        using FakeHttpHandler handler = FakeResponseSequence.Answering([new FakeResponse(HttpStatusCode.NotFound)]);
        AzuraCastApiService service = CreateService(handler);

        await Assert.ThrowsAsync<HttpRequestException>(async () => await service.DownloadPlaylistAsync(BaseUrl, "key", 7, 3, "pls", "no-file", TestContext.Current.CancellationToken));

        string[] expected = ["https://example.com/api/station/7/playlist/3/export/pls"];
        Assert.Equal(expected, handler.Seen.Select(static request => request.Uri.AbsoluteUri), StringComparer.Ordinal);
    }
}
