using System;
using System.Collections.Generic;
using System.Text;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Models.Discord;
using AzzyBot.Bot.Resources;
using AzzyBot.Core.Constants;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// Builds the embeds about an AzuraCast instance: its hardware and its updates.
/// </summary>
internal static class AzuraCastInstanceEmbeds
{
    private static readonly Uri AzuraCastPic = new(UriStrings.AzuraCastPic);
    private static readonly Uri AzuraCastRollingUrl = new(UriStrings.AzuraCastRollingUrl);
    private static readonly Uri AzuraCastStableUrl = new(UriStrings.AzuraCastStableUrl);

    public static DiscordEmbed BuildAzuraCastHardwareStatsEmbed(AzuraHardwareStats stats)
    {
        ArgumentNullException.ThrowIfNull(stats);

        const string Title = "AzuraCast Hardware Stats";
        StringBuilder cpuUsage = new();
        StringBuilder cpuLoads = new();
        StringBuilder memoryUsage = new();
        StringBuilder diskUsage = new();

        // 5 is the initial count of fields which are def added.
        int fieldCount = 5 + ((stats.Network.Count is > 20) ? 20 : stats.Network.Count);
        Dictionary<string, EmbedField> fields = new(fieldCount, StringComparer.Ordinal)
        {
            { "Ping", new(string.Create(CultureConstants.UserText, $"{stats.Ping} ms")) }
        };

        cpuUsage.AppendLine(CultureConstants.UserText, $"IO-Wait: **{stats.Cpu.Total.IoWait}**%");
        cpuUsage.AppendLine(CultureConstants.UserText, $"Stolen: **{stats.Cpu.Total.Steal}**%");
        cpuUsage.AppendLine(CultureConstants.UserText, $"Total: **{stats.Cpu.Total.Usage}**%");

        AppendCpuCores(cpuUsage, stats.Cpu.Cores);
        fields.Add("CPU Usage", new(cpuUsage.ToString()));

        cpuLoads.AppendLine(CultureConstants.UserText, $"1-Min: **{double.Round(stats.Cpu.Load[0], 2, MidpointRounding.ToEven)}**");
        cpuLoads.AppendLine(CultureConstants.UserText, $"5-Min: **{double.Round(stats.Cpu.Load[1], 2, MidpointRounding.ToEven)}**");
        cpuLoads.AppendLine(CultureConstants.UserText, $"15-Min: **{double.Round(stats.Cpu.Load[2], 2, MidpointRounding.ToEven)}**");
        fields.Add("CPU Load", new(cpuLoads.ToString(), isInline: true));

        memoryUsage.AppendLine(CultureConstants.UserText, $"Total: **{stats.Memory.Total}**");
        memoryUsage.AppendLine(CultureConstants.UserText, $"Used: **{stats.Memory.Used}**");
        memoryUsage.AppendLine(CultureConstants.UserText, $"Cached: **{stats.Memory.Cached}**");
        memoryUsage.AppendLine(CultureConstants.UserText, $"Free: **{stats.Memory.Free}**");
        fields.Add("Memory Usage", new(memoryUsage.ToString(), isInline: true));

        diskUsage.AppendLine(CultureConstants.UserText, $"Total: **{stats.Disk.Total}**");
        diskUsage.AppendLine(CultureConstants.UserText, $"Used: **{stats.Disk.Used}**");
        diskUsage.AppendLine(CultureConstants.UserText, $"Free: **{stats.Disk.Free}**");
        fields.Add("Disk Usage", new(diskUsage.ToString(), isInline: true));

        foreach (AzuraNetworkData network in stats.Network)
        {
            if (fields.Count is 25)
                break;

            fields.Add($"Interface: {network.InterfaceName}", new($"Received: **{network.Received.Speed}**\nTransmitted: **{network.Transmitted.Speed}**", isInline: true));
        }

        return EmbedBuilder.CreateBasicEmbed(Title, color: DiscordColor.Orange, thumbnailUrl: AzuraCastPic.OriginalString, fields: fields);
    }

    private static void AppendCpuCores(StringBuilder field, IReadOnlyList<AzuraCoreData> cores)
    {
        // Discord refuses a field with more characters.
        const int FieldLimit = 1024;
        for (int i = 0; i < cores.Count; i++)
        {
            string line = string.Create(CultureConstants.UserText, $"Core {i + 1}: **{cores[i].Usage}**%{Environment.NewLine}");
            int coresAfter = cores.Count - i - 1;
            int reserved = (coresAfter is 0) ? 0 : DescribeHiddenCores(coresAfter).Length;
            if (field.Length + line.Length + reserved is > FieldLimit)
            {
                field.Append(DescribeHiddenCores(cores.Count - i));
                return;
            }

            field.Append(line);
        }
    }

    private static string DescribeHiddenCores(int count)
        => (count is 1) ? "and 1 more core" : string.Create(CultureConstants.UserText, $"and {count} more cores");

    public static DiscordEmbed BuildAzuraCastUpdatesAvailableEmbed(AzuraUpdate update)
    {
        ArgumentNullException.ThrowIfNull(update);

        const string Title = "AzuraCast Updates Available";
        string updateDescription = (update.RollingUpdatesAvailable is 1) ? "update" : "updates";
        string description = (update.NeedsRollingUpdate)
            ? string.Create(CultureConstants.UserText, $"Your AzuraCast installation needs **{update.RollingUpdatesAvailable}** {updateDescription}.")
            : "A new release of AzuraCast is available. Update now to get the latest bug fixes, features and improvements!";

        Dictionary<string, EmbedField> fields = new(3, StringComparer.Ordinal);
        if (!string.IsNullOrEmpty(update.CurrentRelease))
        {
            fields.Add("Current Version", new(update.CurrentRelease));
            if (!string.IsNullOrEmpty(update.LatestRelease) && ((!string.Equals(update.CurrentRelease, update.LatestRelease, StringComparison.OrdinalIgnoreCase)) && update.NeedsReleaseUpdate))
                fields.Add("Latest Version", new(update.LatestRelease));
        }
        else
        {
            fields.Add("Current Version", new("Rolling Release"));
        }

        if (update.CanSwitchToStable)
            fields.Add("Stable Switch Available?", new("Yes"));

        return EmbedBuilder.CreateBasicEmbed(Title, description, DiscordColor.White, thumbnailUrl: AzuraCastPic.OriginalString, fields: fields);
    }

    public static DiscordEmbed BuildAzuraCastUpdatesChangelogEmbed(bool isRolling, string? onlineChangelog = null)
    {
        const string Title = "AzuraCast Updates Changelog";

        StringBuilder body = new();
        if (!string.IsNullOrEmpty(onlineChangelog))
            body.AppendLine(onlineChangelog);

        if (body.Length is > 4096 || Title.Length + body.Length is > 6000)
        {
            Uri changelogUrl = (isRolling) ? AzuraCastRollingUrl : AzuraCastStableUrl;
            body = new($"The changelog is too big to display it in an Embed, you can view it [here]({changelogUrl}).");
        }

        return EmbedBuilder.CreateBasicEmbed(Title, body.ToString(), DiscordColor.White);
    }
}
