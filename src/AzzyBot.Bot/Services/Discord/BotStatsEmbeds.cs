using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.Discord;
using AzzyBot.Bot.Resources;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Enums.General;
using AzzyBot.Core.Models.General;
using AzzyBot.Core.Utilities.General;

using DSharpPlus.Entities;

using Microsoft.Extensions.Hosting;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// Builds the embeds about the bot itself: its hardware and its build.
/// </summary>
internal static class BotStatsEmbeds
{
    public static async Task<DiscordEmbed> BuildAzzyHardwareStatsEmbedAsync(Uri avatarUrl, int ping, bool isRunningInContainer, DateTimeOffset now, CancellationToken cancellationToken = default)
    {
        const string Title = "AzzyBot Hardware Stats";
        const string NotLinux = "To display more information you need to have a linux os.";
        string os = HardwareSharedUtils.GetSystemOs;
        string osArchitecture = HardwareSharedUtils.GetSystemOsArchitecture;
        long uptime = HardwareSharedUtils.GetSystemUptime(in now).ToUnixTimeSeconds();

        Dictionary<string, EmbedField> fields = new(25, StringComparer.Ordinal)
        {
            ["Operating System"] = new(os, isInline: true),
            ["Architecture"] = new(osArchitecture, isInline: true),
            ["Dockerized?"] = new(FormattingSharedUtils.GetReadableBool(isRunningInContainer, ReadableBools.YesNo), isInline: true),
            ["System Uptime"] = new(string.Create(CultureInfo.InvariantCulture, $"<t:{uptime}>"), isInline: true),
            ["Bot Memory"] = new(string.Create(CultureConstants.UserText, $"{SoftwareSharedUtils.GetAppMemoryUsage()} GB"), isInline: true)
        };

        if (ping is not 0)
            fields.Add("Discord Ping", new(string.Create(CultureConstants.UserText, $"{ping} ms"), isInline: true));

        if (!HardwareSharedUtils.CheckIfLinuxOs)
            return EmbedBuilder.CreateBasicEmbed(Title, color: DiscordColor.Orange, thumbnailUrl: avatarUrl?.OriginalString, footerText: NotLinux, fields: fields);

        IReadOnlyDictionary<int, double> cpuUsage = await HardwareSharedUtils.GetSystemCpuAsync(cancellationToken);
        IReadOnlyDictionary<string, double> cpuTemperatures = await HardwareSharedUtils.GetSystemCpuTemperatureAsync(cancellationToken);
        AppCpuLoad cpuLoads = await HardwareSharedUtils.GetSystemCpuLoadAsync(cancellationToken);
        AppMemoryUsage memory = await HardwareSharedUtils.GetSystemMemoryUsageAsync(cancellationToken);
        AppDiskUsage disk = HardwareSharedUtils.GetSystemDiskUsage();
        IReadOnlyDictionary<string, AppNetworkSpeed> networkUsage = await HardwareSharedUtils.GetSystemNetworkUsageAsync(cancellationToken);

        if (cpuTemperatures.Count is > 0)
        {
            StringBuilder cpuTemperatureBuilder = new();
            foreach (KeyValuePair<string, double> pair in cpuTemperatures)
            {
                cpuTemperatureBuilder.AppendLine(CultureConstants.UserText, $"{pair.Key}: **{pair.Value} °C**");
            }

            fields.Add("Temperatures", new(cpuTemperatureBuilder.ToString()));
        }

        if (cpuUsage.Count is > 0)
        {
            StringBuilder cpuUsageBuilder = new();
            foreach (KeyValuePair<int, double> pair in cpuUsage)
            {
                int counter = pair.Key;

                if (counter is 0)
                {
                    cpuUsageBuilder.AppendLine(CultureConstants.UserText, $"Total: **{pair.Value}%**");
                    continue;
                }

                cpuUsageBuilder.AppendLine(CultureConstants.UserText, $"Core {counter}: **{pair.Value}%**");
            }

            fields.Add("CPU Usage", new(cpuUsageBuilder.ToString()));
        }

        if (cpuLoads is not null)
        {
            string cpuLoad = string.Create(CultureConstants.UserText, $"1-Min: **{cpuLoads.OneMinute}**\n5-Min: **{cpuLoads.FiveMinutes}**\n15-Min: **{cpuLoads.FifteenMinutes}**");
            fields.Add("CPU Load", new(cpuLoad, isInline: true));
        }

        if (memory is not null)
        {
            string memoryUsage = string.Create(CultureConstants.UserText, $"Total: **{memory.Total} GB**\nUsed: **{memory.Used} GB**\nFree: **{double.Round(memory.Total - memory.Used, 2, MidpointRounding.ToEven)} GB**");
            fields.Add("Memory Usage", new(memoryUsage, isInline: true));
        }

        if (disk is not null)
        {
            string diskUsage = string.Create(CultureConstants.UserText, $"Total: **{disk.TotalSize} GB**\nUsed: **{disk.TotalUsedSpace} GB**\nFree: **{disk.TotalFreeSpace} GB**");
            fields.Add("Disk Usage", new(diskUsage, isInline: true));
        }

        if (networkUsage.Count is > 0)
        {
            foreach (KeyValuePair<string, AppNetworkSpeed> pair in networkUsage)
            {
                if (fields.Count is 25)
                    break;

                fields.Add($"Interface: {pair.Key}", new(string.Create(CultureConstants.UserText, $"Received: **{pair.Value.Received} KB**\nTransmitted: **{pair.Value.Transmitted} KB**"), isInline: true));
            }
        }

        return EmbedBuilder.CreateBasicEmbed(Title, color: DiscordColor.Orange, thumbnailUrl: avatarUrl?.OriginalString, fields: fields);
    }

    public static DiscordEmbed BuildAzzyInfoStatsEmbed(Uri avatarUrl, string dsharpPlusVersion, string commit, in DateTimeOffset compileDate, int linesOfCode)
    {
        const string Title = "AzzyBot Informational Stats";
        string[] authors = SoftwareSharedUtils.GetAppAuthors.Split(',');
        string sourceCode = string.Create(CultureConstants.UserText, $"{linesOfCode} lines");
        string formattedAuthors = $"- [{authors[0].Trim()}]({UriStrings.GitHubCreatorUri})\n- [{authors[1].Trim()}]({UriStrings.GitHubRepoContribUri})";
        string formattedCommit = $"[{commit}]({UriStrings.GitHubRepoCommitUri}/{commit})";

        Dictionary<string, EmbedField> fields = new(13, StringComparer.Ordinal)
        {
            ["Authors"] = new(formattedAuthors, isInline: true),
            ["Repository"] = new($"[GitHub]({UriStrings.GitHubRepoUri})", isInline: true),
#if DEBUG
            ["Environment"] = new(Environments.Development, isInline: true),
#else
            ["Environment"] = new(Environments.Production, isInline: true),
#endif
            ["Bot Name"] = new(SoftwareSharedUtils.GetAppName, isInline: true),
            ["Bot Version"] = new(SoftwareSharedUtils.GetAppVersion, isInline: true),
            [".NET Version"] = new(SoftwareSharedUtils.GetAppDotNetVersion, isInline: true),
            ["D#+ Version"] = new(dsharpPlusVersion, isInline: true),
            ["Source Code"] = new(sourceCode, isInline: true),
            ["Compilation Date"] = new(string.Create(CultureInfo.InvariantCulture, $"<t:{compileDate.ToLocalTime().ToUnixTimeSeconds()}>"), isInline: true),
            ["AzzyBot GitHub Commit"] = new(formattedCommit),
            ["Uptime"] = new(string.Create(CultureInfo.InvariantCulture, $"<t:{SoftwareSharedUtils.GetAppUptime().ToLocalTime().ToUnixTimeSeconds()}>")),
            ["Licence"] = new($"[AGPL-3.0]({UriStrings.GitHubRepoLicenseUrl})", isInline: true),
            ["Terms Of Service"] = new($"[Terms Of Service]({UriStrings.GitHubRepoTosUrl})", isInline: true),
            ["Privacy Policy"] = new($"[Privacy Policy]({UriStrings.GitHubRepoPrivacyPolicyUrl})", isInline: true)
        };

        return EmbedBuilder.CreateBasicEmbed(Title, color: DiscordColor.Orange, thumbnailUrl: avatarUrl?.OriginalString, fields: fields);
    }
}
