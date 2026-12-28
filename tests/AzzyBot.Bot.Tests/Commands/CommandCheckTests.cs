using System;
using System.Collections.Generic;
using System.Linq;

using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Checks.General;

using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Trees;
using DSharpPlus.Entities;

using Xunit;

namespace AzzyBot.Bot.Tests.Commands;

public sealed class CommandCheckTests
{
    /// <summary>
    /// The debug commands are left out, because only a Debug build has them and only for the server of the bot.
    /// </summary>
    private static bool IsForAdministrators(Command command)
        => !command.FullName.StartsWith("debug ", StringComparison.Ordinal) && command.Attributes.OfType<RequirePermissionsAttribute>().Any(static a => a.UserPermissions.HasPermission(DiscordPermission.Administrator));

    /// <summary>
    /// RequirePermissions is none of these checks, because it does not look at the user of a slash command.
    /// </summary>
    private static bool ChecksTheUserWhenItRuns(Command command)
        => command.Attributes.Any(static a => a is DiscordAdministratorCheckAttribute or AzuraCastDiscordPermissionCheckAttribute or RequireApplicationOwnerAttribute);

    [Fact]
    public void EveryCommandForAdministratorsChecksTheUserWhenItRuns()
    {
        IReadOnlyList<Command> commands = [.. CommandTree.ReadCommands().Where(IsForAdministrators)];

        IEnumerable<string> withoutCheck = commands.Where(static c => !ChecksTheUserWhenItRuns(c)).Select(static c => c.FullName);

        Assert.NotEmpty(commands);
        Assert.Empty(withoutCheck);
    }
}
