using System;
using System.Linq;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Core.Constants;

using DSharpPlus.Entities;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.Discord;

public sealed class AzuraCastInstanceEmbedsTests
{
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

    [Fact]
    public void TheHardwareStatsStopAtTheFieldLimitOfDiscord()
    {
        DiscordEmbed embed = AzuraCastInstanceEmbeds.BuildAzuraCastHardwareStatsEmbed(CreateHardwareStats(interfaces: 30));

        Assert.Equal(25, embed.Fields?.Count);
    }

    [Fact]
    public void TheHardwareStatsCountTheCoresThatDoNotFit()
    {
        DiscordEmbed embed = AzuraCastInstanceEmbeds.BuildAzuraCastHardwareStatsEmbed(CreateHardwareStats(cores: 100));

        string usage = Assert.IsType<string>(EmbedFields.Find(embed, "CPU Usage"));
        int shown = usage.Split('\n').Count(static line => line.StartsWith("Core ", StringComparison.Ordinal));
        Assert.EndsWith(string.Create(CultureConstants.UserText, $"and {100 - shown} more cores"), usage, StringComparison.Ordinal);
        Assert.InRange(usage.Length, 1000, 1024);
    }

    [Fact]
    public void ANewReleaseIsShownBesideTheCurrentOne()
    {
        AzuraUpdate update = new() { CurrentRelease = "0.20.0", LatestRelease = "0.21.0", NeedsReleaseUpdate = true };

        DiscordEmbed embed = AzuraCastInstanceEmbeds.BuildAzuraCastUpdatesAvailableEmbed(update);

        Assert.Equal("0.20.0", EmbedFields.Find(embed, "Current Version"));
        Assert.Equal("0.21.0", EmbedFields.Find(embed, "Latest Version"));
    }

    [Fact]
    public void ARollingInstallationShowsNoReleaseNumber()
    {
        AzuraUpdate update = new() { NeedsRollingUpdate = true, RollingUpdatesAvailable = 2, CanSwitchToStable = true };

        DiscordEmbed embed = AzuraCastInstanceEmbeds.BuildAzuraCastUpdatesAvailableEmbed(update);

        Assert.Equal("Rolling Release", EmbedFields.Find(embed, "Current Version"));
        Assert.Null(EmbedFields.Find(embed, "Latest Version"));
        Assert.Equal("Yes", EmbedFields.Find(embed, "Stable Switch Available?"));
    }
}
