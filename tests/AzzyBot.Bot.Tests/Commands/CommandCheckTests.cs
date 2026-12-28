using System;
using System.Collections.Generic;
using System.Linq;

using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Enums.AzuraCast;
using AzzyBot.Bot.Extensions.AzuraCast;

using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Trees;
using DSharpPlus.Entities;

using Xunit;

namespace AzzyBot.Bot.Tests.Commands;

public sealed class CommandCheckTests
{
    private const string NowPlayingEmbedCommand = "player streaming-nowplaying-embed";
    private static readonly string[] GroupsForAdministratorsOrDjs = ["azuracast", "config", "dj"];

    /// <summary>
    /// The debug commands are left out, because only a Debug build has them and only for the server of the bot.
    /// </summary>
    private static bool IsForAdministrators(Command command)
        => !command.FullName.StartsWith("debug ", StringComparison.Ordinal) && command.Attributes.OfType<RequirePermissionsAttribute>().Any(static a => a.UserPermissions.HasPermission(DiscordPermission.Administrator));

    /// <summary>
    /// RequirePermissions is none of these checks, because it does not look at the user of a slash command.
    /// </summary>
    private static bool ChecksTheUserWhenItRuns(Command command)
        => command.Attributes.Any(static a => a is DiscordAdministratorCheckAttribute or AzuraCastDiscordPermissionCheckAttribute or StationRoleOrAdministratorCheckAttribute or RequireApplicationOwnerAttribute);

    /// <summary>
    /// A server that opens one of these groups to a role in Discord opens every command of the group.
    /// </summary>
    private static bool IsOfAGroupForAdministratorsOrDjs(Command command)
        => GroupsForAdministratorsOrDjs.Contains(command.FullName.Split(' ')[0], StringComparer.Ordinal);

    private static bool NamesARoleOfAStation(Command command)
        => command.Attributes.OfType<AzuraCastDiscordPermissionCheckAttribute>().Any(static a => a.Permissions.Any(static p => p is not AzuraCastDiscordPermission.InstanceAdminGroup));

    [Fact]
    public void EveryCommandThatIsNotForEveryoneChecksTheUserWhenItRuns()
    {
        IReadOnlyList<Command> commands = [.. CommandTree.ReadCommands().Where(static c => IsForAdministrators(c) || IsOfAGroupForAdministratorsOrDjs(c) || string.Equals(c.FullName, NowPlayingEmbedCommand, StringComparison.Ordinal))];

        IEnumerable<string> withoutCheck = commands.Where(static c => !ChecksTheUserWhenItRuns(c)).Select(static c => c.FullName);

        Assert.Contains(NowPlayingEmbedCommand, commands.Select(static c => c.FullName), StringComparer.Ordinal);
        Assert.Empty(withoutCheck);
    }

    [Fact]
    public void EveryCommandForARoleOfAStationHasTheStationOption()
    {
        IReadOnlyList<Command> commands = [.. CommandTree.ReadCommands().Where(NamesARoleOfAStation)];

        IEnumerable<string> withoutStation = commands
            .Where(static c => !c.Parameters.Any(static p => string.Equals(p.Name, CommandContextExtensions.StationOptionName, StringComparison.Ordinal) && (p.Type == typeof(int) || p.Type == typeof(int?))))
            .Select(static c => c.FullName);

        Assert.NotEmpty(commands);
        Assert.Empty(withoutStation);
    }
}
