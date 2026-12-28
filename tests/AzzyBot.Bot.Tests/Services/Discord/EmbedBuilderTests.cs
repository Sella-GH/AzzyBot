using System;
using System.Collections.Generic;
using System.Linq;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Models.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Core.Constants;

using DSharpPlus.Entities;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.Discord;

public sealed class EmbedBuilderTests
{
    private static string? Field(DiscordEmbed embed, string name)
        => embed.Fields?.SingleOrDefault(field => string.Equals(field.Name, name, StringComparison.Ordinal))?.Value;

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

    private static AzuraHardwareStats CreateHardwareStats(int interfaces = 0, int cores = 0)
    {
        AzuraTransmissionData transmission = new() { Speed = "1 KB" };
        AzuraCpuTotalData total = new() { Usage = "10", IoWait = "1", Steal = "0" };
        AzuraCoreData core = new() { Usage = "100", IoWait = "0", Steal = "0" };
        AzuraCpuData cpu = new() { Total = total, Cores = [.. Enumerable.Repeat(core, cores)], Load = [0.5, 0.25, 0.125] };
        AzuraMemoryData memory = new() { Total = "8 GB", Free = "4 GB", Used = "4 GB", Cached = "1 GB" };
        AzuraDiskData disk = new() { Total = "100 GB", Free = "60 GB", Used = "40 GB" };

        return new()
        {
            Cpu = cpu,
            Memory = memory,
            Disk = disk,
            Network = [.. Enumerable.Range(0, interfaces).Select(i => new AzuraNetworkData() { InterfaceName = string.Create(CultureConstants.UserText, $"eth{i}"), Received = transmission, Transmitted = transmission })]
        };
    }

    [Theory]
    [InlineData(0, "**No** files were added.")]
    [InlineData(1, "**1** file was added.")]
    public void TheFileChangesNameNoneOrOne(int added, string expected)
    {
        DiscordEmbed embed = EmbedBuilder.BuildAzuraCastFileChangesEmbed("Station", added, removed: 0);

        Assert.Equal(expected, Field(embed, "Added"));
        Assert.Equal("Station", Field(embed, "Station"));
    }

    [Fact]
    public void TheFileChangesCountSeveralFiles()
    {
        DiscordEmbed embed = EmbedBuilder.BuildAzuraCastFileChangesEmbed("Station", added: 0, removed: 3);

        Assert.Equal(string.Create(CultureConstants.UserText, $"**{3}** files were removed."), Field(embed, "Removed"));
    }

    [Fact]
    public void TheHardwareStatsStopAtTheFieldLimitOfDiscord()
    {
        DiscordEmbed embed = EmbedBuilder.BuildAzuraCastHardwareStatsEmbed(CreateHardwareStats(interfaces: 30));

        Assert.Equal(25, embed.Fields?.Count);
    }

    [Fact]
    public void TheHardwareStatsCountTheCoresThatDoNotFit()
    {
        DiscordEmbed embed = EmbedBuilder.BuildAzuraCastHardwareStatsEmbed(CreateHardwareStats(cores: 100));

        string usage = Assert.IsType<string>(Field(embed, "CPU Usage"));
        int shown = usage.Split('\n').Count(static line => line.StartsWith("Core ", StringComparison.Ordinal));
        Assert.EndsWith(string.Create(CultureConstants.UserText, $"and {100 - shown} more cores"), usage, StringComparison.Ordinal);
        Assert.InRange(usage.Length, 1000, 1024);
    }

    [Fact]
    public void ALiveStreamNamesTheTimeSinceWhichItRuns()
    {
        DateTimeOffset now = new(2026, 1, 15, 12, 0, 0, TimeSpan.Zero);
        AzuraNowPlayingData data = CreateLiveNowPlaying(broadcastStart: 1768474800);

        DiscordEmbed embed = EmbedBuilder.BuildAzuraCastMusicNowPlayingEmbed(data, in now);

        Assert.Equal("<t:1768474800>", Field(embed, "Streaming live since"));
    }

    [Theory]
    [InlineData(false, false, null)]
    [InlineData(true, false, "This song is already queued and will be played soon!")]
    [InlineData(false, true, "This song was played in the last couple of minutes. Give it a break!")]
    [InlineData(true, true, "This song was played in the last couple of minutes. Give it a break!")]
    public void AFoundSongSaysWhyItHasToWait(bool isQueued, bool isPlayed, string? expected)
    {
        SongRequestState state = new() { IsQueued = isQueued, IsPlayed = isPlayed };

        DiscordEmbed embed = EmbedBuilder.BuildAzuraCastMusicSearchSongEmbed(CreateRequest(), state);

        Assert.Equal(expected, embed.Footer?.Text);
    }

    [Fact]
    public void ANewReleaseIsShownBesideTheCurrentOne()
    {
        AzuraUpdate update = new() { CurrentRelease = "0.20.0", LatestRelease = "0.21.0", NeedsReleaseUpdate = true };

        DiscordEmbed embed = EmbedBuilder.BuildAzuraCastUpdatesAvailableEmbed(update);

        Assert.Equal("0.20.0", Field(embed, "Current Version"));
        Assert.Equal("0.21.0", Field(embed, "Latest Version"));
    }

    [Fact]
    public void ARollingInstallationShowsNoReleaseNumber()
    {
        AzuraUpdate update = new() { NeedsRollingUpdate = true, RollingUpdatesAvailable = 2, CanSwitchToStable = true };

        DiscordEmbed embed = EmbedBuilder.BuildAzuraCastUpdatesAvailableEmbed(update);

        Assert.Equal("Rolling Release", Field(embed, "Current Version"));
        Assert.Null(Field(embed, "Latest Version"));
        Assert.Equal("Yes", Field(embed, "Stable Switch Available?"));
    }

    [Theory]
    [InlineData(4096, false)]
    [InlineData(4097, true)]
    public void AChangelogThatIsTooLongBecomesALink(int length, bool isLink)
    {
        Uri url = new("https://example.com/changelog");

        DiscordEmbed embed = EmbedBuilder.BuildAzzyUpdatesChangelogEmbed(new(c: 'a', count: length), url);

        Assert.Equal(isLink, embed.Description?.Contains(url.AbsoluteUri, StringComparison.Ordinal));
    }

    [Fact]
    public void TheHelpOfACommandListsItsParameters()
    {
        Dictionary<string, string> parameters = new(StringComparer.Ordinal) { ["volume (optional)"] = "The volume." };
        CommandHelp command = new("player", "player volume", "Changes the volume.", parameters);

        DiscordEmbed embed = EmbedBuilder.BuildAzzyHelpEmbed(command);

        Assert.Equal("player volume", embed.Title);
        Assert.Equal("Changes the volume.", embed.Description);
        Assert.Equal("The volume.", Field(embed, "volume (optional)"));
    }

    [Fact]
    public void TheHelpOfAGroupListsItsCommands()
    {
        Dictionary<string, string> parameters = [with(StringComparer.Ordinal)];
        CommandHelp[] commands = [new("core", "core help", "Shows the help.", parameters), new("core", "core ping", "Shows the ping.", parameters)];

        DiscordEmbed embed = EmbedBuilder.BuildAzzyHelpEmbed(commands);

        Assert.Equal("Command List For Core Group", embed.Title);
        Assert.Equal("Shows the help.", Field(embed, "core help"));
        Assert.Equal("Shows the ping.", Field(embed, "core ping"));
    }
}
