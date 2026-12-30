using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Models.Discord;
using AzzyBot.Bot.Models.General;
using AzzyBot.Bot.Resources;
using AzzyBot.Bot.Structs.AzuraCast;
using AzzyBot.Bot.Structs.Discord;
using AzzyBot.Bot.Structs.General;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Enums.General;
using AzzyBot.Core.Models.General;
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;

using DSharpPlus.Entities;

using Lavalink4NET.Players;
using Lavalink4NET.Tracks;

using Microsoft.Extensions.Hosting;

namespace AzzyBot.Bot.Services.Discord;

internal static class EmbedBuilder
{
    private static readonly Uri AzuraCastPic = new(UriStrings.AzuraCastPic);
    private static readonly Uri AzuraCastRollingUrl = new(UriStrings.AzuraCastRollingUrl);
    private static readonly Uri AzuraCastStableUrl = new(UriStrings.AzuraCastStableUrl);
    private static readonly Uri SetupInstructions = new(UriStrings.SetupInstructions);

    #region Constants

    private const string AlbumString = "On";
    private const string ArtistString = "By";
    private const string GenreString = "Genre";
    private const string NotSetString = "Not set.";
    private const string StationString = "Station";
    private const string TitleString = "Title";
    private const string DateTimeString = """hh\:mm\:ss""";

    #endregion Constants

    [SuppressMessage("Usage", "CA2234:Pass system uri objects instead of strings", Justification = "To attach local discord files and not an Uri.")]
    private static DiscordEmbedBuilder CreateBasicEmbed(string title, string? description = null, DiscordColor? color = null, EmbedAuthor? author = null, string? thumbnailUrl = null, string? footerText = null, Uri? url = null, Dictionary<string, EmbedField>? fields = null)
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

        return CreateBasicEmbed(Title, color: DiscordColor.Orange, fields: fields);
    }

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

        return CreateBasicEmbed(Title, color: DiscordColor.Orange, thumbnailUrl: AzuraCastPic.OriginalString, fields: fields);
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

    public static DiscordEmbed BuildAzuraCastMusicNowPlayingEmbed(AzuraNowPlayingData data, in DateTimeOffset now, string? playlistName = null)
    {
        ArgumentNullException.ThrowIfNull(data);

        const string Title = "Now Playing";
        string? message = null;
        string thumbnailUrl = (!string.IsNullOrEmpty(data.Live.Art)) ? data.Live.Art : data.NowPlaying.Song.Art;

        Dictionary<string, EmbedField> fields = new(8, StringComparer.Ordinal)
        {
            [StationString] = new(data.Station.Name),
            [TitleString] = new(data.NowPlaying.Song.Title, isInline: true)
        };

        if (!string.IsNullOrEmpty(data.NowPlaying.Song.Artist))
        {
            string artist = data.NowPlaying.Song.Artist
                .Replace(",", " &", StringComparison.Ordinal)
                .Replace(";", " & ", StringComparison.Ordinal);

            fields.Add(ArtistString, new(artist, isInline: true));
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

            string songDuration = duration.ToString(DateTimeString, CultureConstants.UserText);
            string songElapsed = elapsed.ToString(DateTimeString, CultureConstants.UserText);
            string progressBar = FormattingSharedUtils.GetProgressBar(14, elapsed.TotalSeconds, duration.TotalSeconds);

            fields.Add("Duration", new($"{progressBar} `[{songElapsed} / {songDuration}]`"));
        }

        return CreateBasicEmbed(Title, message, DiscordColor.Aquamarine, thumbnailUrl: new(thumbnailUrl), fields: fields);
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
            [TitleString] = new(song.Song.Title, isInline: true),
            [ArtistString] = new(song.Song.Artist, isInline: true)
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

        return CreateBasicEmbed(Title, Description, DiscordColor.Aquamarine, thumbnailUrl: new(song.Song.Art), footerText: footerText, fields: fields);
    }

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

        return CreateBasicEmbed(Title, description, DiscordColor.White, thumbnailUrl: AzuraCastPic.OriginalString, fields: fields);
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

        return CreateBasicEmbed(Title, body.ToString(), DiscordColor.White);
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
            [TitleString] = new(file.Title, isInline: true),
            [ArtistString] = new(file.Artist, isInline: true)
        };

        if (!string.IsNullOrEmpty(file.Album))
            fields.Add(AlbumString, new(file.Album, isInline: true));

        if (!string.IsNullOrEmpty(file.Genre))
            fields.Add(GenreString, new(file.Genre, isInline: true));

        fields.Add("Duration", new(file.LengthText, isInline: true));

        if (!string.IsNullOrEmpty(file.Isrc))
            fields.Add("ISRC", new(file.Isrc));

        fields.Add("File Size", new(string.Create(CultureConstants.UserText, $"{double.Round(fileSize / (1024.0 * 1024.0), 2, MidpointRounding.ToEven)} MB")));

        return CreateBasicEmbed(Title, Description, DiscordColor.SpringGreen, thumbnailUrl: new(stationArt), fields: fields);
    }

    public static DiscordEmbed BuildAzzyAddedEmbed()
    {
        const string Title = "Thanks For Adding Me To Your Server!";
        const string Description = GeneralTextConstants.GuildJoinLegals;

        Dictionary<string, EmbedField> fields = new(1, StringComparer.Ordinal)
        {
            ["Setup Instructions"] = new($"[Set-up guide]({SetupInstructions})")
        };

        return CreateBasicEmbed(Title, Description, DiscordColor.SpringGreen, fields: fields);
    }

    public static DiscordEmbed BuildAzzyInactiveGuildEmbed(in AzzyInactiveGuild inactive, in DateTimeOffset leaveDate, in DateTimeOffset now)
    {
        ArgumentNullException.ThrowIfNull(inactive.Guild, nameof(inactive));

        const string Title = "Configuration Reminder";
        int days = (inactive.HasAcceptedLegals) ? 7 : 3;
        DateTimeOffset end = (leaveDate != DateTimeOffset.MinValue) ? leaveDate : now.AddDays(days);
        long timestamp = end.ToUnixTimeSeconds();

        StringBuilder message = new();
        message.AppendLine(GeneralTextConstants.ReminderBegin);
        if (!inactive.HasAcceptedLegals)
        {
            message.Append(GeneralTextConstants.ReminderLegals);
            message.Append(' ');
            message.AppendLine(GeneralTextConstants.ReminderLegalsFix);
        }

        if (!inactive.HasConfig)
        {
            message.Append(GeneralTextConstants.ReminderConfig);
            message.Append(' ');
            message.AppendLine(GeneralTextConstants.ReminderConfigFix);
        }

        message.AppendLine(GeneralTextConstants.ReminderForceLeaveThreat.Replace("{%TIMEFRAME%}", string.Create(CultureInfo.InvariantCulture, $"<t:{timestamp}:R>"), StringComparison.Ordinal));

        EmbedAuthor author = new()
        {
            IconUrl = inactive.Guild.IconUrl,
            Name = inactive.Guild.Name
        };

        return CreateBasicEmbed(Title, message.ToString(), DiscordColor.Orange, author: author);
    }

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
            return CreateBasicEmbed(Title, color: DiscordColor.Orange, thumbnailUrl: avatarUrl?.OriginalString, footerText: NotLinux, fields: fields);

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

        return CreateBasicEmbed(Title, color: DiscordColor.Orange, thumbnailUrl: avatarUrl?.OriginalString, fields: fields);
    }

    public static DiscordEmbed BuildAzzyExceptionEmbed(AzzyExceptionEmbed values, DiscordUser bot)
    {
        ArgumentNullException.ThrowIfNull(values);
        ArgumentNullException.ThrowIfNull(bot);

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
        builder.WithAuthor(botName, UriStrings.BugReportUri, bot.AvatarUrl);
#if DEBUG
        builder.WithFooter($"Version: {botVersion} / {Environments.Development.ToUpperInvariant()}");
#else
        builder.WithFooter($"Version: {botVersion} / {Environments.Production.ToUpperInvariant()}");
#endif

        return builder;
    }

    public static DiscordEmbed BuildAzzyHelpEmbed(CommandHelp command)
    {
        ArgumentNullException.ThrowIfNull(command);

        string title = command.Name;
        string description = command.Description;

        Dictionary<string, EmbedField> fields = new(command.Parameters.Count, StringComparer.Ordinal);
        foreach (KeyValuePair<string, string> pair in command.Parameters)
        {
            fields.Add(pair.Key, new(pair.Value));
        }

        return CreateBasicEmbed(title, description, DiscordColor.Blurple, fields: fields);
    }

    public static DiscordEmbed BuildAzzyHelpEmbed(IReadOnlyList<CommandHelp> commands)
    {
        ArgumentNullException.ThrowIfNull(commands);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(commands.Count, nameof(commands));

        string title = $"Command List For {string.Concat(commands[0].SubCommand[0].ToString().ToUpperInvariant(), commands[0].SubCommand.AsSpan(1))} Group";

        Dictionary<string, EmbedField> fields = new(commands.Count, StringComparer.Ordinal);
        foreach (CommandHelp command in commands)
        {
            fields.Add(command.Name, new(command.Description, isInline: true));
        }

        return CreateBasicEmbed(title, color: DiscordColor.Blurple, fields: fields);
    }

    public static DiscordEmbed BuildAzzyHelpSetupEmbed()
    {
        const string Title = "Setup Help";
        string description = $"If you need help on how to setup the bot on your server, please check out the following URL:\n\n[Set-up guide]({SetupInstructions})";

        return CreateBasicEmbed(Title, description, DiscordColor.Blurple);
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

        return CreateBasicEmbed(Title, color: DiscordColor.Orange, thumbnailUrl: avatarUrl?.OriginalString, fields: fields);
    }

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

        return CreateBasicEmbed(Title, Description, DiscordColor.White, url: url, fields: fields);
    }

    public static DiscordEmbed BuildAzzyUpdatesChangelogEmbed(string changelog, Uri url)
    {
        // This should never be null or empty but to satisfy the analyser.
        ArgumentException.ThrowIfNullOrEmpty(changelog);

        const string Title = "Changelog";
        string description = changelog;

        if (description.Length is > 4096)
            description = $"The changelog is too big to display it in an Embed, you can view it [here]({url}).";

        return CreateBasicEmbed(Title, description, DiscordColor.White);
    }

    public static DiscordEmbed BuildAzzyUpdatesInstructionsEmbed()
    {
        const string Title = "Update Instructions";
        const string Description = "Please follow the instructions in the [update guide](https://azzybot.github.sellara.dev/guides/install.html#update-the-bot).";

        return CreateBasicEmbed(Title, Description, DiscordColor.White);
    }

    public static DiscordEmbed BuildGetSettingsGuildEmbed(string serverName, GuildEntity guild, string adminRole)
    {
        ArgumentNullException.ThrowIfNull(guild);
        ArgumentException.ThrowIfNullOrWhiteSpace(serverName);

        const string Title = "Settings Overview";
        string description = $"Here are all settings which are currently set for **{serverName}**";

        string adminRoleName = (!string.IsNullOrEmpty(adminRole?.Trim()) && adminRole.Trim() is not "()")
            ? adminRole.Trim()
            : NotSetString;

        string adminNotifyChannel = (guild.Preferences.AdminNotifyChannelId is > 0)
            ? $"<#{guild.Preferences.AdminNotifyChannelId}>"
            : NotSetString;

        Dictionary<string, EmbedField> fields = new(5, StringComparer.Ordinal)
        {
            ["Configuration Complete"] = new(FormattingSharedUtils.GetReadableBool(guild.ConfigSet, ReadableBools.YesNo)),
            ["Legals Accepted"] = new(FormattingSharedUtils.GetReadableBool(guild.LegalsAccepted, ReadableBools.YesNo)),
            ["Server ID"] = new(guild.UniqueId.ToString(CultureConstants.UserText)),
            ["Admin Role"] = new(adminRoleName),
            ["Admin Notify Channel"] = new(adminNotifyChannel)
        };

        return CreateBasicEmbed(Title, description, DiscordColor.White, fields: fields);
    }

    public static DiscordEmbed BuildGetSettingsAzuraInstanceEmbed(AzuraCastEntity azuraCast, string instanceRole)
    {
        ArgumentNullException.ThrowIfNull(azuraCast);

        const string Title = "AzuraCast Settings";
        string baseUrl = (!string.IsNullOrEmpty(azuraCast.BaseUrl)) ? Crypto.Decrypt(azuraCast.BaseUrl) : NotSetString;
        string adminApiKey = (!string.IsNullOrEmpty(azuraCast.AdminApiKey))
            ? Crypto.Decrypt(azuraCast.AdminApiKey)
            : NotSetString;

        string instanceRoleName = (!string.IsNullOrEmpty(instanceRole?.Trim()) && instanceRole.Trim() is not "()")
            ? instanceRole.Trim()
            : NotSetString;

        string notificationChannel = (azuraCast.Preferences.NotificationChannelId is > 0)
            ? $"<#{azuraCast.Preferences.NotificationChannelId}>"
            : NotSetString;

        string outagesChannel = (azuraCast.Preferences.OutagesChannelId is > 0)
            ? $"<#{azuraCast.Preferences.OutagesChannelId}>"
            : NotSetString;

        string instanceOnline = (azuraCast.IsOnline)
            ? "Yes"
            : "No. The stations are listed with their numbers instead of their names.";

        Dictionary<string, EmbedField> fields = new(7, StringComparer.Ordinal)
        {
            ["Base Url"] = new($"||{baseUrl}||"),
            ["Admin Api Key"] = new($"||{adminApiKey}||"),
            ["Instance Online"] = new(instanceOnline),
            ["Instance Admin Role"] = new(instanceRoleName),
            ["Notification Channel"] = new(notificationChannel),
            ["Outages Channel"] = new(outagesChannel),
            ["Automatic Checks"] = new($"- Server Status: {FormattingSharedUtils.GetReadableBool(azuraCast.Checks.ServerStatus, ReadableBools.EnabledDisabled)}\n- Server Status While Offline: {FormattingSharedUtils.GetReadableBool(azuraCast.Checks.ServerStatusWhileOffline, ReadableBools.EnabledDisabled)}\n- Server Status On Command: {FormattingSharedUtils.GetReadableBool(azuraCast.Checks.ServerStatusOnCommand, ReadableBools.EnabledDisabled)}\n- Updates: {FormattingSharedUtils.GetReadableBool(azuraCast.Checks.Updates, ReadableBools.EnabledDisabled)}\n- Updates Changelog: {FormattingSharedUtils.GetReadableBool(azuraCast.Checks.UpdatesShowChangelog, ReadableBools.EnabledDisabled)}")
        };

        return CreateBasicEmbed(Title, color: DiscordColor.White, fields: fields);
    }

    public static IEnumerable<DiscordEmbed> BuildGetSettingsAzuraStationsEmbed(AzuraCastEntity azuraCast, IReadOnlyList<AzzyStationRole> stationRoles, IReadOnlyDictionary<int, string> stationNames, IReadOnlyDictionary<int, int> stationRequests)
    {
        ArgumentNullException.ThrowIfNull(azuraCast);
        ArgumentNullException.ThrowIfNull(stationRoles);

        const string StationTitle = "AzuraCast Stations";
        Dictionary<ulong, string> roleMap = [with(stationRoles.Count)];
        foreach (AzzyStationRole role in stationRoles)
        {
            roleMap.TryAdd(role.Id, role.Name);
        }

        List<DiscordEmbed> embeds = [with(azuraCast.Stations.Count)];
        foreach (AzuraCastStationEntity station in azuraCast.Stations)
        {
            string stationName = stationNames.FirstOrDefault(x => x.Key == station.Id).Value;
            string stationId = station.StationId.ToString(CultureConstants.UserText);
            string apiKey = (!string.IsNullOrEmpty(station.ApiKey)) ? Crypto.Decrypt(station.ApiKey) : NotSetString;
            string stationApiKey = $"||{apiKey}||";

            string stationAdminRole = (station.Preferences.StationAdminRoleId is > 0 && roleMap.TryGetValue(station.Preferences.StationAdminRoleId, out string? adminName))
                ? $"{adminName} ({station.Preferences.StationAdminRoleId})"
                : NotSetString;

            string stationDjRole = (station.Preferences.StationDjRoleId is > 0 && roleMap.TryGetValue(station.Preferences.StationDjRoleId, out string? djName))
                ? $"{djName} ({station.Preferences.StationDjRoleId})"
                : NotSetString;

            string fileUploadChannel = (station.Preferences.FileUploadChannelId is > 0)
                ? $"<#{station.Preferences.FileUploadChannelId}>"
                : NotSetString;

            string fileUploadPath = (!string.IsNullOrEmpty(station.Preferences.FileUploadPath))
                ? station.Preferences.FileUploadPath
                : NotSetString;

            string nowPlayingChannel = (station.Preferences.NowPlayingEmbedChannelId is > 0)
                ? $"<#{station.Preferences.NowPlayingEmbedChannelId}>"
                : NotSetString;

            string requestsChannel = (station.Preferences.RequestsChannelId is > 0)
                ? $"<#{station.Preferences.RequestsChannelId}>"
                : NotSetString;

            int requestCount = stationRequests.FirstOrDefault(x => x.Key == station.Id).Value;
            string showPlaylist = FormattingSharedUtils.GetReadableBool(station.Preferences.ShowPlaylistInNowPlaying, ReadableBools.EnabledDisabled);
            string fileChanges = FormattingSharedUtils.GetReadableBool(station.Checks.FileChanges, ReadableBools.EnabledDisabled);

            Dictionary<string, EmbedField> fields = new(12, StringComparer.Ordinal)
            {
                ["Station Name"] = new(stationName),
                ["Station ID"] = new(stationId),
                ["Station Api Key"] = new(stationApiKey),
                ["File Upload Channel"] = new(fileUploadChannel),
                ["File Upload Path"] = new(fileUploadPath),
                ["Now Playing Channel"] = new(nowPlayingChannel),
                ["Song Requests Channel"] = new(requestsChannel),
                ["Song Request Count"] = new(requestCount.ToString(CultureConstants.UserText)),
                ["Show Playlist In Now Playing"] = new(showPlaylist),
                ["Station Admin Role"] = new(stationAdminRole),
                ["Station DJ Role"] = new(stationDjRole),
                ["Automatic Checks"] = new($"- File Changes: {fileChanges}")
            };

            embeds.Add(CreateBasicEmbed(StationTitle, color: DiscordColor.White, fields: fields));
        }

        return embeds;
    }

    public static Task<DiscordEmbed> BuildGuildAddedEmbedAsync(DiscordGuild guild, bool getInfo = false)
    {
        ArgumentNullException.ThrowIfNull(guild);

        return BuildGuildAddedEmbedCoreAsync(guild, getInfo);
    }

    private static async Task<DiscordEmbed> BuildGuildAddedEmbedCoreAsync(DiscordGuild guild, bool getInfo)
    {
        string title = (getInfo) ? "Guild Information" : "Guild Added";
        string description = (getInfo)
            ? $"Here is everything I know about **{guild.Name}**"
            : $"I was added to **{guild.Name}**.";

        DiscordMember owner = await guild.GetGuildOwnerAsync();

        Dictionary<string, EmbedField> fields = new(4, StringComparer.Ordinal)
        {
            ["Guild ID"] = new(guild.Id.ToString(CultureConstants.UserText)),
            ["Creation Date"] = new(string.Create(CultureInfo.InvariantCulture, $"<t:{guild.CreationTimestamp.ToUnixTimeSeconds()}>")),
            ["Owner"] = new($"{owner.DisplayName} ({owner.Id})", isInline: true),
            ["Members"] = new(guild.MemberCount.ToString(CultureConstants.UserText), isInline: true)
        };

        return CreateBasicEmbed(title, description, DiscordColor.Gold, thumbnailUrl: guild.IconUrl, fields: fields);
    }

    public static DiscordEmbed BuildGuildRemovedEmbed(ulong guildId, in DateTimeOffset now, DiscordGuild? guild = null)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(guildId);

        const string Title = "Guild Removed";
        string description = $"I was removed from **{((!string.IsNullOrEmpty(guild?.Name)) ? guild.Name : guildId)}**.";

        Dictionary<string, EmbedField> fields = new(3, StringComparer.Ordinal);
        if (guild is not null)
        {
            fields.Add("Guild ID", new(guild.Id.ToString(CultureConstants.UserText)));
            fields.Add("Removal Date", new(string.Create(CultureInfo.InvariantCulture, $"<t:{now.ToUnixTimeSeconds()}>")));
            fields.Add("Owner", new(guild.OwnerId.ToString(CultureConstants.UserText)));
        }

        return CreateBasicEmbed(Title, description, DiscordColor.Gold, fields: fields);
    }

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
                builder.AppendLine(CultureConstants.UserText, $"- [{count}] **[{item.Title}]({item.Uri})** by **{item.Author}** ({item.Duration.ToString(DateTimeString, CultureConstants.UserText)})");
                count++;
            }
            else
            {
                builder.AppendLine(CultureConstants.UserText, $"- **[{item.Title}]({item.Uri})** by **{item.Author}** ({item.Duration.ToString(DateTimeString, CultureConstants.UserText)})");
            }
        }

        return CreateBasicEmbed(title, builder.ToString(), DiscordColor.Blurple);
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
            [TitleString] = new(track.Title, isInline: true),
            [ArtistString] = new(track.Author, isInline: true)
        };

        string songDuration = track.Duration.ToString(DateTimeString, CultureConstants.UserText);
        string songElapsed = elapsed.Value.ToString(DateTimeString, CultureConstants.UserText);
        string progressBar = FormattingSharedUtils.GetProgressBar(14, elapsed.Value.TotalSeconds, track.Duration.TotalSeconds);

        fields.Add("Duration", new($"{progressBar} `[{songElapsed} / {songDuration}]`"));

        return CreateBasicEmbed(Title, color: DiscordColor.Aquamarine, thumbnailUrl: track.ArtworkUri?.OriginalString ?? string.Empty, url: track.Uri, fields: fields);
    }
}
