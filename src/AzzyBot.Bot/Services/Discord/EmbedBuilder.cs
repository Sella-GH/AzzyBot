using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;

using AzzyBot.Bot.Models.Discord;
using AzzyBot.Bot.Resources;
using AzzyBot.Bot.Structs.Discord;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// Creates the basic embed and holds what several kinds of embeds share.
/// </summary>
internal static class EmbedBuilder
{
    public static readonly Uri SetupInstructions = new(UriStrings.SetupInstructions);

    public const string ArtistString = "By";
    public const string TitleString = "Title";
    public const string DateTimeString = """hh\:mm\:ss""";

    [SuppressMessage("Usage", "CA2234:Pass system uri objects instead of strings", Justification = "To attach local discord files and not an Uri.")]
    public static DiscordEmbedBuilder CreateBasicEmbed(string title, string? description = null, DiscordColor? color = null, EmbedAuthor? author = null, string? thumbnailUrl = null, string? footerText = null, Uri? url = null, Dictionary<string, EmbedField>? fields = null)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(title);

        DiscordEmbedBuilder builder = new()
        {
            Title = title
        };

        if (!string.IsNullOrWhiteSpace(description))
            builder.Description = description;

        if (color is not null)
            builder.Color = color.Value;

        if (thumbnailUrl is not null)
        {
            if (thumbnailUrl.StartsWith("attachment://", StringComparison.OrdinalIgnoreCase))
            {
                builder.WithThumbnail(thumbnailUrl);
            }
            else
            {
                Uri thumbnailUri = new(thumbnailUrl);
                builder.WithThumbnail(thumbnailUri);
            }
        }

        if (author is not null)
            builder.WithAuthor(author.Value.Name, author.Value.Url, author.Value.IconUrl);

        if (!string.IsNullOrWhiteSpace(footerText))
            builder.WithFooter(footerText);

        if (url is not null)
            builder.WithUrl(url);

        if (fields is not null)
        {
            foreach (KeyValuePair<string, EmbedField> field in fields)
            {
                builder.AddField(field.Key, field.Value.Description, field.Value.IsInline);
            }
        }

        return builder;
    }
}
