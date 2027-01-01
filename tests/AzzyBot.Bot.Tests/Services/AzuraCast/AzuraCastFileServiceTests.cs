using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Core.Services.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using Microsoft.Extensions.Logging.Testing;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

[Collection(nameof(Crypto))]
public sealed class AzuraCastFileServiceTests : IDisposable
{
    private readonly DirectoryInfo _directory = Directory.CreateTempSubdirectory();
    private readonly IAzuraCastApiService _stubApi = DispatchProxy.Create<IAzuraCastApiService, FakeCalls>();
    private readonly IDbActions _stubDbActions = DispatchProxy.Create<IDbActions, FakeCalls>();
    private readonly IDiscordBotService _mockBot = DispatchProxy.Create<IDiscordBotService, FakeCalls>();

    public void Dispose()
        => _directory.Delete(recursive: true);

    private static FakeCalls Fake<T>(T proxy)
        => Assert.IsType<FakeCalls>(proxy, exactMatch: false);

    private static AzuraCastStationEntity Station()
        => new()
        {
            Id = 3,
            StationId = 7,
            AzuraCastId = 2,
            AzuraCast = new()
            {
                Id = 2,
                GuildId = 1,
                BaseUrl = Crypto.Encrypt("https://example.com/"),
                AdminApiKey = Crypto.Encrypt("key"),
                Guild = new() { UniqueId = 42 },
                Preferences = new() { NotificationChannelId = 5 }
            }
        };

    [Fact]
    public async Task TheListsOfAReportThatFailsAreDeletedAsync()
    {
        AzuraStation station = new() { Id = 7, Name = "Station", Shortcode = "station", IsPublic = true, Mounts = [], HlsEnabled = false, HlsIsDefault = false };
        AzuraFile song = new() { UniqueId = "u", SongId = "s", Path = "song.mp3", Artist = "a", Title = "t" };
        IEnumerable<AzuraFile> online = [song];
        Fake(_stubApi).Answer($"get_{nameof(IAzuraCastApiService.FilePath)}", _ => _directory.FullName);
        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetStationAsync), _ => Task.FromResult<AzuraStation?>(station));
        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetFilesOnlineBasicAsync), _ => Task.FromResult<IEnumerable<AzuraFile>?>(online));
        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetFilesLocalAsync), static _ => Task.FromResult<IEnumerable<AzuraFile>>([]));
        Fake(_stubDbActions).Answer(nameof(IDbActions.UpdateAzuraCastStationChecksAsync), static _ => Task.CompletedTask);
        List<string> attached = [];
        Task<bool> FailAsync(object?[] args)
        {
            attached.AddRange(Assert.IsType<IEnumerable<string>>(args[3], exactMatch: false).Where(File.Exists));

            return Task.FromException<bool>(new InvalidOperationException("The message is too large."));
        }

        Fake(_mockBot).Answer(nameof(IDiscordBotService.SendMessageAsync), FailAsync);
        AzuraCastFileService service = new(new FakeLogger<AzuraCastFileService>(), _stubApi, _stubDbActions, _mockBot, TimeProvider.System);

        await Assert.ThrowsAsync<InvalidOperationException>(async () => await service.CheckForFileChangesAsync(Station(), TestContext.Current.CancellationToken));

        Assert.Single(attached);
        Assert.All(attached, static path => Assert.False(File.Exists(path)));
    }

    [Fact]
    public async Task AMissingStationIsReportedAsync()
    {
        Fake(_stubApi).Answer($"get_{nameof(IAzuraCastApiService.FilePath)}", _ => _directory.FullName);
        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetStationAsync), static _ => Task.FromException<AzuraStation?>(new AzuraCastRequestException()));
        Fake(_mockBot).Answer(nameof(IDiscordBotService.SendMessageAsync), static _ => Task.FromResult(true));
        AzuraCastFileService service = new(new FakeLogger<AzuraCastFileService>(), _stubApi, _stubDbActions, _mockBot, TimeProvider.System);

        await service.CheckForFileChangesAsync(Station(), TestContext.Current.CancellationToken);

        Assert.Equal([nameof(IDiscordBotService.SendMessageAsync)], Fake(_mockBot).Calls);
    }

    [Fact]
    public async Task AReportOfChangedFilesIsFinishedWhenTheBotStopsAsync()
    {
        using CancellationTokenSource stop = new();
        AzuraStation station = new() { Id = 7, Name = "Station", Shortcode = "station", IsPublic = true, Mounts = [], HlsEnabled = false, HlsIsDefault = false };
        AzuraFile song = new() { UniqueId = "u", SongId = "s", Path = "song.mp3", Artist = "a", Title = "t" };
        IEnumerable<AzuraFile> online = [song];
        Fake(_stubApi).Answer($"get_{nameof(IAzuraCastApiService.FilePath)}", _ => _directory.FullName);
        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetStationAsync), _ => Task.FromResult<AzuraStation?>(station));
        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetFilesOnlineBasicAsync), _ => Task.FromResult<IEnumerable<AzuraFile>?>(online));
        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetFilesLocalAsync), static _ => Task.FromResult<IEnumerable<AzuraFile>>([]));
        async Task StopAsync(object?[] args)
            => await stop.CancelAsync();

        Fake(_stubDbActions).Answer(nameof(IDbActions.UpdateAzuraCastStationChecksAsync), StopAsync);
        Fake(_mockBot).Answer(nameof(IDiscordBotService.SendMessageAsync), static _ => Task.FromResult(true));
        AzuraCastFileService service = new(new FakeLogger<AzuraCastFileService>(), _stubApi, _stubDbActions, _mockBot, TimeProvider.System);

        await service.CheckForFileChangesAsync(Station(), stop.Token);

        Assert.Single(_directory.GetFiles("1-2-3-7-files.json"));
        Assert.Equal([nameof(IDiscordBotService.SendMessageAsync)], Fake(_mockBot).Calls);
    }
}
