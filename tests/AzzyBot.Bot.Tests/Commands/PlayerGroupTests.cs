using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Commands.MusicStreaming;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.MusicStreaming;
using AzzyBot.Bot.Tests.Services.AzuraCast;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using Microsoft.Extensions.Logging.Testing;

using Xunit;

namespace AzzyBot.Bot.Tests.Commands;

public sealed class PlayerGroupTests
{
    private const ulong GuildId = 42;

    private static PlayerGroup CreateGroup(MusicStreamingEntity? stored)
    {
        IDbActions stubDbActions = DispatchProxy.Create<IDbActions, FakeCalls>();
        Assert.IsType<FakeCalls>(stubDbActions, exactMatch: false).Answer(nameof(IDbActions.ReadMusicStreamingAsync), _ => Task.FromResult(stored));

        return new(new FakeLogger<PlayerGroup>(), DispatchProxy.Create<IAzuraCastApiService, FakeUnusedService>(), stubDbActions, DispatchProxy.Create<IMusicStreamingService, FakeUnusedService>(), DispatchProxy.Create<IAzuraCastLookupService, FakeUnusedService>());
    }

    [Theory]
    [InlineData(80, 30, 80)]
    [InlineData(50, 30, 50)]
    [InlineData(null, 30, 30)]
    [InlineData(null, null, 50)]
    public async Task TheNamedVolumeCountsBeforeTheSavedOneAsync(int? chosen, int? saved, int expected)
    {
        MusicStreamingEntity? stored = (saved is null) ? null : new() { Volume = saved.Value };

        int volume = await CreateGroup(stored).ChooseVolumeAsync(GuildId, chosen, TestContext.Current.CancellationToken);

        Assert.Equal(expected, volume);
    }
}
