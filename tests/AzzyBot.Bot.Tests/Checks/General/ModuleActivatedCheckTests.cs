using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Enums.General;
using AzzyBot.Bot.Tests.Services.AzuraCast;
using AzzyBot.Data.Services.General;

using Microsoft.Extensions.Logging.Testing;

using Xunit;

namespace AzzyBot.Bot.Tests.Checks.General;

public sealed class ModuleActivatedCheckTests
{
    private readonly IDbActions _dbActions = DispatchProxy.Create<IDbActions, FakeLookupDbActions>();

    private FakeLookupDbActions Database
        => Assert.IsType<FakeLookupDbActions>(_dbActions, exactMatch: false);

    [Fact]
    public async Task AModuleAfterTheFirstIsCheckedTooAsync()
    {
        Database.Guild = new() { LegalsAccepted = true };
        ModuleActivatedCheck check = new(new FakeLogger<ModuleActivatedCheck>(), _dbActions);

        string? failure = await check.CheckModulesAsync([AzzyModules.LegalTerms, AzzyModules.AzuraCast], 42);

        Assert.Equal(ModuleCheckTextConstants.AzuraCastIsNull, failure);
    }
}
