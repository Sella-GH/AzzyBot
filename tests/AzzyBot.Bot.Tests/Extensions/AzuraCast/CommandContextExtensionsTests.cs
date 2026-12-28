using System;
using System.Collections.Generic;
using System.Linq;

using AzzyBot.Bot.Extensions.AzuraCast;
using AzzyBot.Bot.Tests.Commands;
using AzzyBot.Bot.Tests.Services.AzuraCast;

using DSharpPlus.Commands.Trees;

using Xunit;

namespace AzzyBot.Bot.Tests.Extensions.AzuraCast;

public sealed class CommandContextExtensionsTests
{
    [Fact]
    public void TheStationOfACommandIsNullUntilItNamesOne()
    {
        Command command = CommandTree.ReadCommands().Single(static c => string.Equals(c.FullName, "dj skip-song", StringComparison.Ordinal));
        CommandParameter station = command.Parameters.Single(static p => string.Equals(p.Name, CommandContextExtensions.StationOptionName, StringComparison.Ordinal));
        FakeCommandContext stubWithout = new();
        FakeCommandContext stubUnset = new() { Arguments = new Dictionary<CommandParameter, object?>() { [station] = null } };
        FakeCommandContext stubZero = new() { Arguments = new Dictionary<CommandParameter, object?>() { [station] = 0 } };

        int?[] stations = [stubWithout.ReadStationOption(), stubUnset.ReadStationOption(), stubZero.ReadStationOption()];

        Assert.Equal([null, null, 0], stations);
    }
}
