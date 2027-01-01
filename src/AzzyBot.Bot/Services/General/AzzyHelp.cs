using System;
using System.Collections.Generic;
using System.Linq;

using AzzyBot.Bot.Models.General;

using DSharpPlus.Commands.Trees;
using DSharpPlus.Entities;

namespace AzzyBot.Bot.Services.General;

internal static class AzzyHelp
{
    private static bool CheckIfMemberHasPermission(bool adminServer, bool approvedDebug, DiscordMember member, string command)
    {
        DiscordPermissions permissions = member.Permissions;

        return command switch
        {
            "admin" => adminServer,
            "azuracast" => permissions.HasPermission(DiscordPermission.Administrator),
            "config" => permissions.HasPermission(DiscordPermission.Administrator),
            "core" => true,
            "debug" => approvedDebug && permissions.HasPermission(DiscordPermission.Administrator),
            "dj" => true,
            "music" => true,
            "player" => true,
            _ => false
        };
    }

    public static IReadOnlyDictionary<string, List<CommandHelp>> GetAllCommands(IReadOnlyDictionary<string, Command> commands, AzzyHelpViewer viewer)
    {
        ArgumentNullException.ThrowIfNull(commands);
        ArgumentNullException.ThrowIfNull(viewer);
        ArgumentOutOfRangeException.ThrowIfZero(commands.Count, nameof(commands));

        return GetCommandGroups(commands, viewer);
    }

    /// <summary>
    /// Returns <see langword="null"/> when the member sees no command with this name.
    /// </summary>
    public static CommandHelp? FindCommand(IReadOnlyDictionary<string, Command> commands, string commandName, AzzyHelpViewer viewer)
    {
        ArgumentNullException.ThrowIfNull(commands);
        ArgumentNullException.ThrowIfNull(viewer);
        ArgumentOutOfRangeException.ThrowIfZero(commands.Count, nameof(commands));
        ArgumentException.ThrowIfNullOrWhiteSpace(commandName);

        string[] parts = commandName.Split(' ');

        return GetCommandGroups(commands, viewer, singleCommand: true).Where(c => string.Equals(c.Key, parts[0], StringComparison.OrdinalIgnoreCase)).SelectMany(static r => r.Value).FirstOrDefault(c => string.Equals(c.Name, commandName, StringComparison.OrdinalIgnoreCase));
    }

    /// <summary>
    /// Says whether the command belongs to a group that the help does not show to this member.
    /// </summary>
    public static bool IsHidden(IReadOnlyDictionary<string, Command> commands, string commandName, AzzyHelpViewer viewer)
    {
        ArgumentNullException.ThrowIfNull(commands);
        ArgumentException.ThrowIfNullOrWhiteSpace(commandName);
        ArgumentNullException.ThrowIfNull(viewer);

        string groupName = commandName.Split(' ')[0];
        Command? group = commands.Values.FirstOrDefault(c => c.Subcommands.Count is > 0 && string.Equals(c.Name, groupName, StringComparison.OrdinalIgnoreCase));

        return group is not null && !CheckIfMemberHasPermission(viewer.IsAdminServer, viewer.IsApprovedDebug, viewer.Member, group.Name);
    }

    private static Dictionary<string, List<CommandHelp>> GetCommandGroups(IReadOnlyDictionary<string, Command> commands, AzzyHelpViewer viewer, bool singleCommand = false)
    {
        List<string> commandGroups = [.. commands.Where(c => c.Value.Subcommands.Count is > 0 && CheckIfMemberHasPermission(viewer.IsAdminServer, viewer.IsApprovedDebug, viewer.Member, c.Value.Name)).Select(static c => c.Value.Name)];
        Dictionary<string, List<CommandHelp>> groupedCommands = new(commands.Count, StringComparer.Ordinal);
        foreach (string group in commandGroups)
        {
            Command command = commands[group];
            List<CommandHelp> subCommands = GetCommands([.. command.Subcommands.Where(static c => c.Description is not "No description provided.")], command.Name, singleCommand);
            foreach (Command subCommand in command.Subcommands.Where(static c => c.Subcommands.Count is > 0))
            {
                subCommands.AddRange(GetCommands(subCommand.Subcommands, command.Name, singleCommand));
            }

            groupedCommands.Add(group, subCommands);
        }

        return groupedCommands;
    }

    private static List<CommandHelp> GetCommands(IReadOnlyList<Command> commands, string subCommand = "", bool singleCommand = false)
    {
        List<CommandHelp> commandHelps = [with(commands.Count)];
        foreach (Command command in commands)
        {
            string description = command.Description ?? "No description provided.";
            Dictionary<string, string> parameters = [with(StringComparer.Ordinal)];
            if (singleCommand)
                parameters = GetCommandParameters(command);

            commandHelps.Add(new CommandHelp(subCommand, command.FullName, description, parameters));
        }

        return commandHelps;
    }

    private static Dictionary<string, string> GetCommandParameters(Command command)
    {
        ArgumentNullException.ThrowIfNull(command);

        Dictionary<string, string> parameters = new(command.Parameters.Count, StringComparer.Ordinal);
        foreach (CommandParameter parameter in command.Parameters)
        {
            string parameterName = parameter.Name ?? "No name provided";
            string parameterDescription = parameter.Description ?? "No description provided.";
            if (parameter.DefaultValue.HasValue)
            {
                parameterName += " (optional)";
            }
            else
            {
                parameterName += " (required)";
            }

            parameters.Add(parameterName, parameterDescription);
        }

        return parameters;
    }
}
