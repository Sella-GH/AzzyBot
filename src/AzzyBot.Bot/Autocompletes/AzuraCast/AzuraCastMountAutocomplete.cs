using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using System.Text;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Models.General;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Core.Constants;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Autocompletes.AzuraCast;

internal sealed class AzuraCastMountAutocomplete(ILogger<AzuraCastMountAutocomplete> logger, IAzuraCastApiService azuraCast, ICronJobManager cronJobManager, IDbActions dbActions, IDiscordBotService botService, IWebRequestService webRequest) : IAutoCompleteProvider
{
    private readonly ILogger<AzuraCastMountAutocomplete> _logger = logger;
    private readonly IAzuraCastApiService _azuraCast = azuraCast;
    private readonly ICronJobManager _cronJobManager = cronJobManager;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly IWebRequestService _webRequest = webRequest;

    public ValueTask<IEnumerable<DiscordAutoCompleteChoice>> AutoCompleteAsync(AutoCompleteContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return AutoCompleteCoreAsync(context, context.Guild);
    }

    private async ValueTask<IEnumerable<DiscordAutoCompleteChoice>> AutoCompleteCoreAsync(AutoCompleteContext context, DiscordGuild guild)
    {
        int stationId = AzuraCastAutocompleteLookup.ReadStationOption(context) ?? 0;
        if (stationId is 0)
            return [];

        AzuraCastStationEntity? station = await AzuraCastAutocompleteLookup.ReadStationAsync(_dbActions, _logger, guild.Id, stationId);
        if (station is null)
            return [];

        if (!station.AzuraCast.IsOnline)
            return [];

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(station.AzuraCast, station);

        AzuraStation? azuraStation;
        try
        {
            azuraStation = await _azuraCast.GetStationAsync(baseUrl, apiKey, stationId);
            if (azuraStation is null)
            {
                await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **station** ({stationId}) endpoint.\n{_azuraCast.AzuraCastPermissionsGuide}"));
                return [];
            }
        }
        catch (AzuraCastRequestException exception)
        {
            await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, exception.DescribeForUser());
            return [];
        }
        catch (Exception exception) when (exception is HttpRequestException or InvalidOperationException)
        {
            _cronJobManager.RunAzuraStatusPingJob(station.AzuraCast);
            return [];
        }

        string? playingMountPoint = await FindPlayingMountPointAsync(baseUrl, apiKey, stationId);

        string? search = context.UserInput;
        int maxMounts = (azuraStation.HlsEnabled) ? 24 : 25;
        List<DiscordAutoCompleteChoice> results = [with(25)];
        foreach (AzuraStationMount mount in azuraStation.Mounts)
        {
            if (results.Count == maxMounts)
                break;

            if (!string.IsNullOrWhiteSpace(search) && !mount.Name.Contains(search, StringComparison.OrdinalIgnoreCase))
                continue;

            results.Add(AutocompleteChoices.Create(DescribeMount(mount, azuraStation.HlsIsDefault, playingMountPoint), mount.Id));
        }

        if ((string.IsNullOrWhiteSpace(search) || search.Contains("hls", StringComparison.OrdinalIgnoreCase)) && azuraStation.HlsEnabled)
        {
            DiscordAutoCompleteChoice? hlsChoice = await ReadHlsChoiceAsync(baseUrl, apiKey, stationId, azuraStation.HlsIsDefault, playingMountPoint);
            if (hlsChoice is not null)
                results.Add(hlsChoice);
        }

        return results;
    }

    private async Task<string?> FindPlayingMountPointAsync(Uri baseUrl, string apiKey, int stationId)
    {
        // Try to detect if the bot is already listening to the station.
        IEnumerable<AzuraStationListener>? listeners = await _azuraCast.GetStationListenersAsync(baseUrl, apiKey, stationId);
        AzzyIpAddresses ipAddresses = await _webRequest.GetIpAddressesAsync();
        return listeners?.FirstOrDefault(l => string.Equals(l.Ip, ipAddresses.Ipv4, StringComparison.Ordinal) || string.Equals(l.Ip, ipAddresses.Ipv6, StringComparison.Ordinal))?.MountName;
    }

    private static string DescribeMount(AzuraStationMount mount, bool hlsIsDefault, string? playingMountPoint)
    {
        StringBuilder name = new();
        if (!string.IsNullOrEmpty(playingMountPoint) && string.Equals(playingMountPoint, mount.Name, StringComparison.OrdinalIgnoreCase))
            name.Append("(Currently Playing) ");

        if (!mount.Name.Contains("kbps", StringComparison.OrdinalIgnoreCase))
        {
            name.Append(CultureConstants.UserText, $"{mount.Name} ({mount.Bitrate} kbps - {mount.Format})");
        }
        else
        {
            name.Append(mount.Name);
        }

        string listenerWord = (mount.Listeners.Total is not 1) ? "Listeners" : "Listener";
        name.Append(CultureConstants.UserText, $" - {mount.Listeners.Total} {listenerWord}");
        if (mount.IsDefault && !hlsIsDefault)
            name.Append(" (Default)");

        return name.ToString();
    }

    private async Task<DiscordAutoCompleteChoice?> ReadHlsChoiceAsync(Uri baseUrl, string apiKey, int stationId, bool isDefault, string? playingMountPoint)
    {
        IEnumerable<AzuraHlsMount>? readMounts = await _azuraCast.GetStationHlsMountPointsAsync(baseUrl, apiKey, stationId);
        List<AzuraHlsMount> hlsMounts = [.. readMounts ?? []];
        if (hlsMounts.Count is 0)
            return null;

        int hlsMaxBitrate = hlsMounts.Max(static m => m.Bitrate);
        int hlsMinBitrate = hlsMounts.Min(static m => m.Bitrate);
        int hlsListeners = hlsMounts.Sum(static m => m.Listeners);

        StringBuilder name = new();
        if (!string.IsNullOrEmpty(playingMountPoint) && hlsMounts.Exists(m => string.Equals($"HLS: {m.Name}", playingMountPoint, StringComparison.OrdinalIgnoreCase)))
            name.Append("(Currently Playing) ");

        name.Append("HTTP Live Streaming ");
        name.Append(CultureConstants.UserText, $"({hlsMinBitrate} - {hlsMaxBitrate} kbps - AAC) ");
        string listenerWord = (hlsListeners is not 1) ? "Listeners" : "Listener";
        name.Append(CultureConstants.UserText, $"- {hlsListeners} {listenerWord}");
        if (isDefault)
            name.Append(" (Default)");

        return new(name.ToString(), 0);
    }
}
