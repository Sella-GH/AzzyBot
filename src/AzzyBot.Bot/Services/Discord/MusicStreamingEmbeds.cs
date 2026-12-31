using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;

using AzzyBot.Bot.Models.Discord;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Utilities.General;

using DSharpPlus.Entities;

using Lavalink4NET.Players;
using Lavalink4NET.Tracks;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// Builds the embeds about the music that the bot plays.
/// </summary>
internal static class MusicStreamingEmbeds
{
    public static DiscordEmbed BuildMusicStreamingHistoryEmbed(IEnumerable<ITrackQueueItem> history, bool isQueue = false)
    {
        string title = (isQueue) ? "Upcoming Song Queue" : "Song History";
        StringBuilder builder = new();

        int count = 0;
        foreach (LavalinkTrack item in history.Where(static i => i.Track is not null).Select(static i => i.Track!))
        {
            if (title.Length + builder.Length is > 6000)
                break;

            if (isQueue)
            {
                builder.AppendLine(CultureConstants.UserText, $"- [{count}] **[{item.Title}]({item.Uri})** by **{item.Author}** ({item.Duration.ToString(EmbedBuilder.DateTimeString, CultureConstants.UserText)})");
                count++;
            }
            else
            {
                builder.AppendLine(CultureConstants.UserText, $"- **[{item.Title}]({item.Uri})** by **{item.Author}** ({item.Duration.ToString(EmbedBuilder.DateTimeString, CultureConstants.UserText)})");
            }
        }

        return EmbedBuilder.CreateBasicEmbed(title, builder.ToString(), DiscordColor.Blurple);
    }

    public static DiscordEmbed BuildMusicStreamingNowPlayingEmbed(LavalinkTrack track, TimeSpan? elapsed)
    {
        ArgumentNullException.ThrowIfNull(track);
        if (elapsed is null)
            throw new ArgumentNullException(nameof(elapsed), "Elapsed time cannot be null.");

        const string Title = "Now Playing";

        Dictionary<string, EmbedField> fields = new(4, StringComparer.Ordinal)
        {
            ["Source"] = new(track.SourceName ?? "Not defined"),
            [EmbedBuilder.TitleString] = new(track.Title, isInline: true),
            [EmbedBuilder.ArtistString] = new(track.Author, isInline: true)
        };

        string songDuration = track.Duration.ToString(EmbedBuilder.DateTimeString, CultureConstants.UserText);
        string songElapsed = elapsed.Value.ToString(EmbedBuilder.DateTimeString, CultureConstants.UserText);
        string progressBar = FormattingSharedUtils.GetProgressBar(14, elapsed.Value.TotalSeconds, track.Duration.TotalSeconds);

        fields.Add("Duration", new($"{progressBar} `[{songElapsed} / {songDuration}]`"));

        return EmbedBuilder.CreateBasicEmbed(Title, color: DiscordColor.Aquamarine, thumbnailUrl: track.ArtworkUri?.OriginalString ?? string.Empty, url: track.Uri, fields: fields);
    }
}
