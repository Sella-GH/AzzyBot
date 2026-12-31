using System;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Core.Constants;

using DSharpPlus.Entities;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.Discord;

public sealed class AzuraCastStationEmbedsTests
{
    private static AzuraRequest CreateRequest()
    {
        AzuraSongData song = new()
        {
            SongId = "s1",
            Artist = "Artist",
            Title = "Title",
            Text = "Artist - Title",
            Art = "https://example.com/art.jpg"
        };

        return new() { RequestId = "r1", Song = song };
    }

    private static AzuraNowPlayingData CreateLiveNowPlaying(long broadcastStart)
    {
        AzuraStation station = new() { Id = 1, Name = "Station", Shortcode = "station", IsPublic = true, Mounts = [], HlsEnabled = false, HlsIsDefault = false };
        AzuraNowPlaying nowPlaying = new() { PlayedAt = broadcastStart, Duration = 0, IsRequest = false, Song = CreateRequest().Song, Elapsed = 0 };
        AzuraNowPlayingLive live = new() { IsLive = true, StreamerName = "DJ", BroadcastStart = broadcastStart };

        return new() { Station = station, NowPlaying = nowPlaying, Listeners = new(), Live = live, IsOnline = true };
    }

    [Theory]
    [InlineData(0, "**No** files were added.")]
    [InlineData(1, "**1** file was added.")]
    public void TheFileChangesNameNoneOrOne(int added, string expected)
    {
        DiscordEmbed embed = AzuraCastStationEmbeds.BuildAzuraCastFileChangesEmbed("Station", added, removed: 0);

        Assert.Equal(expected, EmbedFields.Find(embed, "Added"));
        Assert.Equal("Station", EmbedFields.Find(embed, "Station"));
    }

    [Fact]
    public void TheFileChangesCountSeveralFiles()
    {
        DiscordEmbed embed = AzuraCastStationEmbeds.BuildAzuraCastFileChangesEmbed("Station", added: 0, removed: 3);

        Assert.Equal(string.Create(CultureConstants.UserText, $"**{3}** files were removed."), EmbedFields.Find(embed, "Removed"));
    }

    [Fact]
    public void ALiveStreamNamesTheTimeSinceWhichItRuns()
    {
        DateTimeOffset now = new(2026, 1, 15, 12, 0, 0, TimeSpan.Zero);
        AzuraNowPlayingData data = CreateLiveNowPlaying(broadcastStart: 1768474800);

        DiscordEmbed embed = AzuraCastStationEmbeds.BuildAzuraCastMusicNowPlayingEmbed(data, in now);

        Assert.Equal("<t:1768474800>", EmbedFields.Find(embed, "Streaming live since"));
    }

    [Theory]
    [InlineData(false, false, null)]
    [InlineData(true, false, "This song is already queued and will be played soon!")]
    [InlineData(true, true, "This song was played in the last couple of minutes. Give it a break!")]
    public void AFoundSongSaysWhyItHasToWait(bool isQueued, bool isPlayed, string? expected)
    {
        SongRequestState state = new() { IsQueued = isQueued, IsPlayed = isPlayed };

        DiscordEmbed embed = AzuraCastStationEmbeds.BuildAzuraCastMusicSearchSongEmbed(CreateRequest(), state);

        Assert.Equal(expected, embed.Footer?.Text);
    }
}
