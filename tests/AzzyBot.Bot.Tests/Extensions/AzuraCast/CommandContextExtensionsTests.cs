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
    public void TheStationOfACommandIsZeroUntilItNamesOne()
    {
        Command command = CommandTree.ReadCommands().Single(static c => string.Equals(c.FullName, "dj skip-song", StringComparison.Ordinal));
        CommandParameter station = command.Parameters.Single(static p => string.Equals(p.Name, CommandContextExtensions.StationOptionName, StringComparison.Ordinal));
        FakeCommandContext without = new();
        FakeCommandContext unset = new() { Arguments = new Dictionary<CommandParameter, object?>() { [station] = null } };
        FakeCommandContext chosen = new() { Arguments = new Dictionary<CommandParameter, object?>() { [station] = 7 } };

        int[] stations = [without.ReadStationOption(), unset.ReadStationOption(), chosen.ReadStationOption()];

        Assert.Equal([0, 0, 7], stations);
    }
}
