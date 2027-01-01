using System;
using System.Collections.Generic;
using System.Globalization;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Models.Discord;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Utilities.General;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// Builds the embeds about the songs and files of an AzuraCast station.
/// </summary>
internal static class AzuraCastStationEmbeds
{
    private const string AlbumString = "On";
    private const string GenreString = "Genre";
    private const string StationString = "Station";

    public static DiscordEmbed BuildAzuraCastFileChangesEmbed(string stationName, int added, int removed)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(stationName);

        const string Title = "File Changes";
        string addedFiles = "**No** files were added.";
        string removedFiles = "**No** files were removed.";

        if (added is 1)
        {
            addedFiles = "**1** file was added.";
        }
        else if (added is not 0)
        {
            addedFiles = string.Create(CultureConstants.UserText, $"**{added}** files were added.");
        }

        if (removed is 1)
        {
            removedFiles = "**1** file was removed.";
        }
        else if (removed is not 0)
        {
            removedFiles = string.Create(CultureConstants.UserText, $"**{removed}** files were removed.");
        }

        Dictionary<string, EmbedField> fields = new(StringComparer.Ordinal)
        {
            [StationString] = new(stationName),
            ["Added"] = new(addedFiles),
            ["Removed"] = new(removedFiles)
        };

        return EmbedBuilder.CreateBasicEmbed(Title, color: DiscordColor.Orange, fields: fields);
    }

    public static DiscordEmbed BuildAzuraCastMusicNowPlayingEmbed(AzuraNowPlayingData data, in DateTimeOffset now, string? playlistName = null)
    {
        ArgumentNullException.ThrowIfNull(data);

        const string Title = "Now Playing";
        string? message = null;
        string art = (!string.IsNullOrEmpty(data.Live.Art)) ? data.Live.Art : data.NowPlaying.Song.Art;
        string? thumbnailUrl = (!string.IsNullOrEmpty(art)) ? art : null;

        Dictionary<string, EmbedField> fields = new(8, StringComparer.Ordinal)
        {
            [StationString] = new(data.Station.Name),
            [EmbedBuilder.TitleString] = new(data.NowPlaying.Song.Title, isInline: true)
        };

        if (!string.IsNullOrEmpty(data.NowPlaying.Song.Artist))
        {
            string artist = data.NowPlaying.Song.Artist
                .Replace(",", " &", StringComparison.Ordinal)
                .Replace(";", " & ", StringComparison.Ordinal);

            fields.Add(EmbedBuilder.ArtistString, new(artist, isInline: true));
        }

        if (!string.IsNullOrEmpty(data.NowPlaying.Song.Album))
        {
            string album = data.NowPlaying.Song.Album
                .Replace(",", " &", StringComparison.Ordinal)
                .Replace(";", " & ", StringComparison.Ordinal);

            fields.Add(AlbumString, new(album, isInline: true));
        }

        if (!string.IsNullOrEmpty(data.NowPlaying.Song.Genre))
            fields.Add(GenreString, new(data.NowPlaying.Song.Genre, isInline: true));

        bool isLive = data.Live.IsLive;
        // Fix for #305 because you can also stream over Icecast.
        bool isIcecastLive = data.NowPlaying.Duration is 0;

        if (isLive)
        {
            DateTimeOffset streamStart = (data.Live.BroadcastStart is not null)
                ? DateTimeOffset.FromUnixTimeSeconds(data.Live.BroadcastStart.Value)
                : now;

            message = $"Currently served *live* by the one and only **{data.Live.StreamerName}**";
            fields.Add("Streaming live since", new(string.Create(CultureInfo.InvariantCulture, $"<t:{streamStart.ToUnixTimeSeconds()}>")));
        }
        else if (isIcecastLive)
        {
            message = "Currently served *live* by a great dj";
        }
        else
        {
            if (!string.IsNullOrEmpty(playlistName))
                fields.Add("Playlist", new(playlistName, isInline: true));

            TimeSpan duration = TimeSpan.FromSeconds(data.NowPlaying.Duration);
            TimeSpan elapsed = TimeSpan.FromSeconds(data.NowPlaying.Elapsed);

            string songDuration = duration.ToString(EmbedBuilder.DateTimeString, CultureConstants.UserText);
            string songElapsed = elapsed.ToString(EmbedBuilder.DateTimeString, CultureConstants.UserText);
            string progressBar = FormattingSharedUtils.GetProgressBar(14, elapsed.TotalSeconds, duration.TotalSeconds);

            fields.Add("Duration", new($"{progressBar} `[{songElapsed} / {songDuration}]`"));
        }

        return EmbedBuilder.CreateBasicEmbed(Title, message, DiscordColor.Aquamarine, thumbnailUrl: thumbnailUrl, fields: fields);
    }

    public static DiscordEmbed BuildAzuraCastMusicSearchSongEmbed(AzuraRequest song, SongRequestState state)
    {
        ArgumentNullException.ThrowIfNull(song);
        ArgumentNullException.ThrowIfNull(state);

        const string Title = "Song Search";
        const string Description = "Here is the song you requested.";
        string? footerText = null;

        Dictionary<string, EmbedField> fields = new(5, StringComparer.Ordinal)
        {
            [EmbedBuilder.TitleString] = new(song.Song.Title, isInline: true),
            [EmbedBuilder.ArtistString] = new(song.Song.Artist, isInline: true)
        };

        if (!string.IsNullOrEmpty(song.Song.Album))
            fields.Add(AlbumString, new(song.Song.Album, isInline: true));

        if (!string.IsNullOrEmpty(song.Song.Genre))
            fields.Add(GenreString, new(song.Song.Genre));

        if (!string.IsNullOrEmpty(song.Song.Isrc))
            fields.Add("ISRC", new(song.Song.Isrc));

        if (state.IsQueued)
            footerText = "This song is already queued and will be played soon!";

        if (state.IsPlayed)
            footerText = "This song was played in the last couple of minutes. Give it a break!";

        return EmbedBuilder.CreateBasicEmbed(Title, Description, DiscordColor.Aquamarine, thumbnailUrl: new(song.Song.Art), footerText: footerText, fields: fields);
    }

    public static DiscordEmbed BuildAzuraCastUploadFileEmbed(AzuraFileDetails file, int fileSize, string stationName, string stationArt)
    {
        ArgumentNullException.ThrowIfNull(file);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(fileSize);

        const string Title = "File Uploaded";
        const string Description = "Your song was uploaded successfully.";

        Dictionary<string, EmbedField> fields = new(8, StringComparer.Ordinal)
        {
            [StationString] = new(stationName),
            [EmbedBuilder.TitleString] = new(file.Title, isInline: true),
            [EmbedBuilder.ArtistString] = new(file.Artist, isInline: true)
        };

        if (!string.IsNullOrEmpty(file.Album))
            fields.Add(AlbumString, new(file.Album, isInline: true));

        if (!string.IsNullOrEmpty(file.Genre))
            fields.Add(GenreString, new(file.Genre, isInline: true));

        fields.Add("Duration", new(file.LengthText, isInline: true));

        if (!string.IsNullOrEmpty(file.Isrc))
            fields.Add("ISRC", new(file.Isrc));

        fields.Add("File Size", new(string.Create(CultureConstants.UserText, $"{double.Round(fileSize / (1024.0 * 1024.0), 2, MidpointRounding.ToEven)} MB")));

        return EmbedBuilder.CreateBasicEmbed(Title, Description, DiscordColor.SpringGreen, thumbnailUrl: new(stationArt), fields: fields);
    }
}
