using System;
using System.Collections.Generic;
using System.Globalization;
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
using AzzyBot.Core.Services.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Autocompletes.AzuraCast;

public sealed class AzuraCastMountAutocomplete(ILogger<AzuraCastMountAutocomplete> logger, IAzuraCastApiService azuraCast, ICronJobManager cronJobManager, IDbActions dbActions, IDiscordBotService botService, IWebRequestService webRequest) : IAutoCompleteProvider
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
        int stationId = Convert.ToInt32(context.Options.Single(static o => string.Equals(o.Name, "station", StringComparison.Ordinal) && o.Value is not null).Value, CultureInfo.InvariantCulture);
        if (stationId is 0)
            return [];

        AzuraCastStationEntity? station = await _dbActions.ReadAzuraCastStationAsync(guild.Id, stationId, loadAzuraCast: true, loadAzuraCastPreferences: true);
        if (station is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(guild.Id, 0, stationId);
            return [];
        }

        if (!station.AzuraCast.IsOnline)
            return [];

        Uri baseUrl = new(Crypto.Decrypt(station.AzuraCast.BaseUrl));
        string apiKey = (string.IsNullOrEmpty(station.ApiKey))
            ? Crypto.Decrypt(station.AzuraCast.AdminApiKey)
            : Crypto.Decrypt(station.ApiKey);

        AzuraStation? azuraStation = null;
        try
        {
            azuraStation = await _azuraCast.GetStationAsync(baseUrl, apiKey, stationId);
            if (azuraStation is null)
            {
                await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **station** ({stationId}) endpoint.\n{_azuraCast.AzuraCastPermissionsWiki}"));
                return [];
            }
        }
        catch (Exception exception) when (exception is HttpRequestException or InvalidOperationException)
        {
            _cronJobManager.RunAzuraStatusPingJob(station.AzuraCast);
            return [];
        }

        // Try to detect if the bot is already listening to the station.
        IEnumerable<AzuraStationListener>? listeners = await _azuraCast.GetStationListenersAsync(baseUrl, apiKey, stationId);
        AzzyIpAddresses ipAddresses = await _webRequest.GetIpAddressesAsync();
        string? playingMountPoint = listeners?.FirstOrDefault(l => string.Equals(l.Ip, ipAddresses.Ipv4, StringComparison.Ordinal) || string.Equals(l.Ip, ipAddresses.Ipv6, StringComparison.Ordinal))?.MountName;

        string? search = context.UserInput;
        int maxMounts = (azuraStation.HlsEnabled) ? 24 : 25;
        List<DiscordAutoCompleteChoice> results = [with(25)];
        foreach (AzuraStationMount mount in azuraStation.Mounts)
        {
            if (results.Count == maxMounts)
                break;

            if (!string.IsNullOrWhiteSpace(search) && !mount.Name.Contains(search, StringComparison.OrdinalIgnoreCase))
                continue;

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
            if (mount.IsDefault && !azuraStation.HlsIsDefault)
                name.Append(" (Default)");

            results.Add(new(name.ToString(), mount.Id));
        }

        if ((string.IsNullOrWhiteSpace(search) || search.Contains("hls", StringComparison.OrdinalIgnoreCase)) && azuraStation.HlsEnabled)
        {
            IEnumerable<AzuraHlsMount>? hlsMounts = await _azuraCast.GetStationHlsMountPointsAsync(baseUrl, apiKey, stationId);
            if (hlsMounts is null)
                return results;

            int hlsMaxBitrate = hlsMounts.Max(static m => m.Bitrate);
            int hlsMinBitrate = hlsMounts.Min(static m => m.Bitrate);
            int hlsListeners = hlsMounts.Sum(static m => m.Listeners);

            StringBuilder name = new();
            if (!string.IsNullOrEmpty(playingMountPoint) && hlsMounts.Any(m => string.Equals($"HLS: {m.Name}", playingMountPoint, StringComparison.OrdinalIgnoreCase)))
                name.Append("(Currently Playing) ");

            name.Append("HTTP Live Streaming ");
            name.Append(CultureConstants.UserText, $"({hlsMinBitrate} - {hlsMaxBitrate} kbps - AAC) ");
            string listenerWord = (hlsListeners is not 1) ? "Listeners" : "Listener";
            name.Append(CultureConstants.UserText, $"- {hlsListeners} {listenerWord}");
            if (azuraStation.HlsIsDefault)
                name.Append(" (Default)");

            results.Add(new(name.ToString(), 0));
        }

        return results;
    }
}
