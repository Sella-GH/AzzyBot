using System;
using System.Collections.Generic;
using System.Linq;

using AzzyBot.Bot.Models.Discord;
using AzzyBot.Bot.Structs.AzuraCast;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Enums.General;
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// Builds the embeds that show the settings of a guild.
/// </summary>
internal static class SettingsEmbeds
{
    private const string NotSetString = "Not set.";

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

        return EmbedBuilder.CreateBasicEmbed(Title, description, DiscordColor.White, fields: fields);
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

        return EmbedBuilder.CreateBasicEmbed(Title, color: DiscordColor.White, fields: fields);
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

            embeds.Add(EmbedBuilder.CreateBasicEmbed(StationTitle, color: DiscordColor.White, fields: fields));
        }

        return embeds;
    }
}
