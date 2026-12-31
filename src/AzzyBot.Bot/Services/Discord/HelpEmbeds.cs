using System;
using System.Collections.Generic;

using AzzyBot.Bot.Models.Discord;
using AzzyBot.Bot.Models.General;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// Builds the embeds of the help.
/// </summary>
internal static class HelpEmbeds
{
    public static DiscordEmbed BuildAzzyHelpEmbed(CommandHelp command)
    {
        ArgumentNullException.ThrowIfNull(command);

        string title = command.Name;
        string description = command.Description;

        Dictionary<string, EmbedField> fields = new(command.Parameters.Count, StringComparer.Ordinal);
        foreach (KeyValuePair<string, string> pair in command.Parameters)
        {
            fields.Add(pair.Key, new(pair.Value));
        }

        return EmbedBuilder.CreateBasicEmbed(title, description, DiscordColor.Blurple, fields: fields);
    }

    public static DiscordEmbed BuildAzzyHelpEmbed(IReadOnlyList<CommandHelp> commands)
    {
        ArgumentNullException.ThrowIfNull(commands);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(commands.Count, nameof(commands));

        string title = $"Command List For {string.Concat(commands[0].SubCommand[0].ToString().ToUpperInvariant(), commands[0].SubCommand.AsSpan(1))} Group";

        Dictionary<string, EmbedField> fields = new(commands.Count, StringComparer.Ordinal);
        foreach (CommandHelp command in commands)
        {
            fields.Add(command.Name, new(command.Description, isInline: true));
        }

        return EmbedBuilder.CreateBasicEmbed(title, color: DiscordColor.Blurple, fields: fields);
    }

    public static DiscordEmbed BuildAzzyHelpSetupEmbed()
    {
        const string Title = "Setup Help";
        string description = $"If you need help on how to setup the bot on your server, please check out the following URL:\n\n[Set-up guide]({EmbedBuilder.SetupInstructions})";

        return EmbedBuilder.CreateBasicEmbed(Title, description, DiscordColor.Blurple);
    }
}
