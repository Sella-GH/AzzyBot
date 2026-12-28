using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;

using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Commands.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Trees;
using DSharpPlus.Entities;

using Xunit;

namespace AzzyBot.Bot.Tests.Commands;

public sealed class CommandCheckTests
{
    /// <summary>
    /// Reads every command of the bot as DSharpPlus builds it, with the checks of its groups.
    /// </summary>
    private static IEnumerable<Command> ReadCommands()
    {
        return typeof(ConfigGroup).Assembly.GetTypes()
            .Where(static t => !t.IsNested && t.IsDefined(typeof(CommandAttribute)))
            .SelectMany(static t => CommandBuilder.From(t).Build().Flatten())
            .Where(static c => c.Method is not null);
    }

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
        IReadOnlyList<Command> commands = [.. ReadCommands().Where(IsForAdministrators)];

        IEnumerable<string> withoutCheck = commands.Where(static c => !ChecksTheUserWhenItRuns(c)).Select(static c => c.FullName);

        Assert.NotEmpty(commands);
        Assert.Empty(withoutCheck);
    }
}
