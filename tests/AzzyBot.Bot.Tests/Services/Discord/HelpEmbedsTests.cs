using System;
using System.Collections.Generic;

using AzzyBot.Bot.Models.General;
using AzzyBot.Bot.Services.Discord;

using DSharpPlus.Entities;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.Discord;

public sealed class HelpEmbedsTests
{
    [Fact]
    public void TheHelpOfACommandListsItsParameters()
    {
        Dictionary<string, string> parameters = new(StringComparer.Ordinal) { ["volume (optional)"] = "The volume." };
        CommandHelp command = new("player", "player volume", "Changes the volume.", parameters);

        DiscordEmbed embed = HelpEmbeds.BuildAzzyHelpEmbed(command);

        Assert.Equal("player volume", embed.Title);
        Assert.Equal("Changes the volume.", embed.Description);
        Assert.Equal("The volume.", EmbedFields.Find(embed, "volume (optional)"));
    }

    [Fact]
    public void TheHelpOfAGroupListsItsCommands()
    {
        Dictionary<string, string> parameters = [with(StringComparer.Ordinal)];
        CommandHelp[] commands = [new("core", "core help", "Shows the help.", parameters), new("core", "core ping", "Shows the ping.", parameters)];

        DiscordEmbed embed = HelpEmbeds.BuildAzzyHelpEmbed(commands);

        Assert.Equal("Command List For Core Group", embed.Title);
        Assert.Equal("Shows the help.", EmbedFields.Find(embed, "core help"));
        Assert.Equal("Shows the ping.", EmbedFields.Find(embed, "core ping"));
    }
}
