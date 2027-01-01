using System;
using System.Collections.Generic;
using System.Text;

using AzzyBot.Bot.Models.Discord;
using AzzyBot.Bot.Resources;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Utilities.General;

using DSharpPlus.Entities;

using Microsoft.Extensions.Hosting;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// Builds the embed that reports an exception.
/// </summary>
internal static class ErrorReportEmbed
{
    /// <summary>
    /// Builds the embed of one exception.
    /// </summary>
    /// <param name="values">The exception and what is known about its command.</param>
    /// <param name="bot">The user of the bot, or <see langword="null"/> before its first connection to Discord.</param>
    public static DiscordEmbed BuildAzzyExceptionEmbed(AzzyExceptionEmbed values, DiscordUser? bot)
    {
        ArgumentNullException.ThrowIfNull(values);

        string os = HardwareSharedUtils.GetSystemOs;
        string architecture = HardwareSharedUtils.GetSystemOsArchitecture;
        string botName = SoftwareSharedUtils.GetAppName;
        string botVersion = SoftwareSharedUtils.GetAppVersion;

        string description = (values.Exception.Message.Length is <= 4096)
            ? values.Exception.Message
            : "Description too big for embed.";

        DiscordEmbedBuilder builder = new()
        {
            Title = values.Exception.GetType().Name,
            Description = description,
            Color = DiscordColor.Red
        };

        if (!string.IsNullOrEmpty(values.JsonMessage))
            builder.AddField("Advanced Error", values.JsonMessage);

        builder.AddField("Timestamp", values.Timestamp);

        if (!string.IsNullOrEmpty(values.Exception.Source))
            builder.AddField("Source", values.Exception.Source);

        if (values.Guild is not null)
            builder.AddField("Guild", values.Guild);

        if (values.Message is not null)
            builder.AddField("Message", values.Message);

        if (values.UserMention is not null)
            builder.AddField("User", values.UserMention);

        if (!string.IsNullOrEmpty(values.CommandName))
            builder.AddField("Command", values.CommandName);

        if (values.CommandOptions?.Count is > 0)
        {
            StringBuilder stringBuilder = new();
            foreach (KeyValuePair<string, string> pair in values.CommandOptions)
            {
                stringBuilder.AppendLine(CultureConstants.UserText, $"**{pair.Key}**: {pair.Value}");
            }

            builder.AddField("Options", stringBuilder.ToString());
        }

        builder.AddField("OS", os);
        builder.AddField("Arch", architecture);
        builder.WithAuthor(botName, UriStrings.BugReportUri, bot?.AvatarUrl);
#if DEBUG
        builder.WithFooter($"Version: {botVersion} / {Environments.Development.ToUpperInvariant()}");
#else
        builder.WithFooter($"Version: {botVersion} / {Environments.Production.ToUpperInvariant()}");
#endif

        return builder;
    }
}
