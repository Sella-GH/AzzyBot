using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using Microsoft.Extensions.Logging.Testing;

using Xunit;

namespace AzzyBot.Bot.Tests.Checks.AzuraCast;

public sealed class AzuraCastOnlineCheckTests
{
    private readonly IDbActions _stubDbActions = DispatchProxy.Create<IDbActions, FakeCalls>();
    private readonly IAzuraCastPingService _mockPing = DispatchProxy.Create<IAzuraCastPingService, FakeCalls>();

    private static FakeCalls Fake<T>(T proxy)
        => Assert.IsType<FakeCalls>(proxy, exactMatch: false);

    private async Task<string?> CheckAsync(bool isOnline, bool serverStatus = false, bool onCommand = true)
    {
        AzuraCastChecksEntity checks = new() { ServerStatus = serverStatus, ServerStatusOnCommand = onCommand };
        AzuraCastEntity azuraCast = new() { IsOnline = isOnline, Checks = checks };
        Fake(_stubDbActions).Answer(nameof(IDbActions.ReadAzuraCastAsync), _ => Task.FromResult<AzuraCastEntity?>(azuraCast));

        return await new AzuraCastOnlineCheck(new FakeLogger<AzuraCastOnlineCheck>(), _stubDbActions, _mockPing).CheckInstanceAsync(42);
    }

    [Theory]
    [InlineData(true, true)]
    [InlineData(false, false)]
    public async Task ACommandRunsOnlyWhenTheOfflineInstanceIsBackAsync(bool isBack, bool isAccepted)
    {
        Fake(_mockPing).Answer(nameof(IAzuraCastPingService.PingInstanceAsync), _ => Task.FromResult(isBack));

        string? refusal = await CheckAsync(isOnline: false);

        Assert.Equal(isAccepted, refusal is null);
    }

    [Theory]
    [InlineData(true, true)]
    [InlineData(false, false)]
    public async Task AnOfflineInstanceIsNotAskedWhenAnotherCheckDoesItOrTheSwitchIsOffAsync(bool serverStatus, bool onCommand)
    {
        string? refusal = await CheckAsync(isOnline: false, serverStatus, onCommand);

        Assert.NotNull(refusal);
        Assert.Empty(Fake(_mockPing).Calls);
    }

    [Fact]
    public async Task AnInstanceThatIsOnlineIsNotAskedAsync()
    {
        string? refusal = await CheckAsync(isOnline: true);

        Assert.Null(refusal);
        Assert.Empty(Fake(_mockPing).Calls);
    }
}
