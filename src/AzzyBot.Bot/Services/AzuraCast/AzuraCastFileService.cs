using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Serialization.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Services.AzuraCast;

public sealed class AzuraCastFileService(ILogger<AzuraCastFileService> logger, IAzuraCastApiService azuraCast, IDbActions dbActions, IDiscordBotService discordBotService, TimeProvider timeProvider) : IAzuraCastFileService
{
    private readonly ILogger<AzuraCastFileService> _logger = logger;
    private readonly IAzuraCastApiService _azuraCast = azuraCast;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = discordBotService;
    private readonly TimeProvider _timeProvider = timeProvider;

    public Task CheckForFileChangesAsync(AzuraCastStationEntity station)
    {
        ArgumentNullException.ThrowIfNull(station);

        return CheckForFileChangesCoreAsync(station);
    }

    private async Task CheckForFileChangesCoreAsync(AzuraCastStationEntity station)
    {
        if (!Directory.Exists(_azuraCast.FilePath))
            Directory.CreateDirectory(_azuraCast.FilePath);

        Uri baseUrl = new(Crypto.Decrypt(station.AzuraCast.BaseUrl));
        string apiKey = (string.IsNullOrEmpty(station.ApiKey))
            ? Crypto.Decrypt(station.AzuraCast.AdminApiKey)
            : Crypto.Decrypt(station.ApiKey);

        AzuraStation? azuraStation = await _azuraCast.GetStationAsync(baseUrl, apiKey, station.StationId);
        if (azuraStation is null)
        {
            await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **station** endpoint on station ID: {station.StationId}.\n{_azuraCast.AzuraCastPermissionsWiki}"));
            return;
        }

        IEnumerable<AzuraFile>? onlineFiles = await _azuraCast.GetFilesOnlineBasicAsync(baseUrl, apiKey, station.StationId);
        if (onlineFiles is null)
        {
            await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **files** endpoint on station *{azuraStation.Name}* (ID: {station.StationId}).\n{_azuraCast.AzuraCastPermissionsWiki}"));
            return;
        }

        IEnumerable<AzuraFile> localFiles = await _azuraCast.GetFilesLocalAsync(station.AzuraCast.GuildId, station.AzuraCastId, station.Id, station.StationId);

        await CheckIfFilesWereModifiedAsync(onlineFiles, localFiles, station, azuraStation.Name, station.AzuraCast.Preferences.NotificationChannelId);
    }

    private Task CheckIfFilesWereModifiedAsync(IEnumerable<AzuraFile> onlineFiles, IEnumerable<AzuraFile> localFiles, AzuraCastStationEntity station, string stationName, ulong channelId)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(channelId);
        ArgumentException.ThrowIfNullOrWhiteSpace(stationName);

        return CheckIfFilesWereModifiedCoreAsync(onlineFiles, localFiles, station, stationName, channelId);
    }

    private async Task CheckIfFilesWereModifiedCoreAsync(IEnumerable<AzuraFile> onlineFiles, IEnumerable<AzuraFile> localFiles, AzuraCastStationEntity station, string stationName, ulong channelId)
    {
        HashSet<AzuraFile> onlineHashSet = new(onlineFiles, new AzuraFileComparer());
        HashSet<AzuraFile> localHashSet = new(localFiles, new AzuraFileComparer());

        List<AzuraFile> addedFiles = [.. onlineHashSet.Except(localHashSet)];
        List<AzuraFile> removedFiles = [.. localHashSet.Except(onlineHashSet)];
        bool filesChanged = addedFiles.Count is not 0 || removedFiles.Count is not 0;
        await _dbActions.UpdateAzuraCastStationChecksAsync(station.AzuraCast.Guild.UniqueId, station.StationId, updateLastFileChangesCheck: true);
        if (!filesChanged)
            return;

        _logger.BackgroundServiceStationFilesChanged(station.AzuraCast.GuildId, station.AzuraCastId, station.Id, station.StationId);

        string addedFileName = Path.Combine(_azuraCast.FilePath, string.Create(CultureInfo.InvariantCulture, $"{_timeProvider.GetLocalNow():yyyy-MM-dd_HH-mm-ss-fffffff}-{station.AzuraCast.GuildId}-{station.AzuraCastId}-{station.Id}-{station.StationId}-added.txt"));
        string removedFileName = Path.Combine(_azuraCast.FilePath, string.Create(CultureInfo.InvariantCulture, $"{_timeProvider.GetLocalNow():yyyy-MM-dd_HH-mm-ss-fffffff}-{station.AzuraCast.GuildId}-{station.AzuraCastId}-{station.Id}-{station.StationId}-removed.txt"));
        StringBuilder added = new();
        StringBuilder removed = new();
        List<string> paths = [with(addedFiles.Count + removedFiles.Count)];

        if (addedFiles.Count is not 0)
        {
            foreach (AzuraFile addedFile in addedFiles)
            {
                added.AppendLine(addedFile.Path);
            }

            await FileSharedUtils.WriteToFileAsync(addedFileName, added.ToString());
            paths.Add(addedFileName);
        }

        if (removedFiles.Count is not 0)
        {
            foreach (AzuraFile removedFile in removedFiles)
            {
                removed.AppendLine(removedFile.Path);
            }

            await FileSharedUtils.WriteToFileAsync(removedFileName, removed.ToString());
            paths.Add(removedFileName);
        }

        await FileSharedUtils.WriteToFileAsync(Path.Combine(_azuraCast.FilePath, string.Create(CultureInfo.InvariantCulture, $"{station.AzuraCast.GuildId}-{station.AzuraCastId}-{station.Id}-{station.StationId}-files.json")), JsonSerializer.Serialize(onlineFiles, JsonSourceGen.Default.IEnumerableAzuraFile));
        DiscordEmbed embed = EmbedBuilder.BuildAzuraCastFileChangesEmbed(stationName, addedFiles.Count, removedFiles.Count);
        await _botService.SendMessageAsync(channelId, $"Changes in the files of station **{stationName}** detected. Check the details below.", [embed], paths);
    }
}
