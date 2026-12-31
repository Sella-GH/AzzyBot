using System;
using System.Collections.Generic;
using System.Globalization;

using AzzyBot.Bot.Models.Discord;
using AzzyBot.Core.Utilities.General;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// Builds the embeds about a new version of the bot.
/// </summary>
internal static class BotUpdateEmbeds
{
    public static DiscordEmbed BuildAzzyUpdatesAvailableEmbed(string version, in DateTimeOffset updateDate, Uri url)
    {
        ArgumentNullException.ThrowIfNull(version);

        const string Title = "Azzy Updates Available";
        const string Description = "Update now to get the latest bug fixes, features and improvements!";
        string yourVersion = SoftwareSharedUtils.GetAppVersion;

        Dictionary<string, EmbedField> fields = new(3, StringComparer.Ordinal)
        {
            ["Release Date"] = new(string.Create(CultureInfo.InvariantCulture, $"<t:{updateDate.ToLocalTime().ToUnixTimeSeconds()}>")),
            ["Your Version"] = new(yourVersion),
            ["New Version"] = new(version)
        };

        return EmbedBuilder.CreateBasicEmbed(Title, Description, DiscordColor.White, url: url, fields: fields);
    }

    public static DiscordEmbed BuildAzzyUpdatesChangelogEmbed(string changelog, Uri url)
    {
        // This should never be null or empty but to satisfy the analyser.
        ArgumentException.ThrowIfNullOrEmpty(changelog);

        const string Title = "Changelog";
        string description = changelog;

        if (description.Length is > 4096)
            description = $"The changelog is too big to display it in an Embed, you can view it [here]({url}).";

        return EmbedBuilder.CreateBasicEmbed(Title, description, DiscordColor.White);
    }

    public static DiscordEmbed BuildAzzyUpdatesInstructionsEmbed()
    {
        const string Title = "Update Instructions";
        const string Description = "Please follow the instructions in the [update guide](https://azzybot.github.sellara.dev/guides/install.html#update-the-bot).";

        return EmbedBuilder.CreateBasicEmbed(Title, Description, DiscordColor.White);
    }
}
