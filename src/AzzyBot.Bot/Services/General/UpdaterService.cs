using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.General;
using AzzyBot.Bot.Serialization.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Settings;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Services.General;

public sealed class UpdaterService(ILogger<UpdaterService> logger, IOptions<AzzyBotSettings> botSettings, IOptions<CoreUpdaterSettings> updaterSettings, IDbActions dbActions, IDiscordBotService botService, IWebRequestService webService, TimeProvider timeProvider) : IUpdaterService
{
    private readonly ILogger<UpdaterService> _logger = logger;
    private readonly AzzyBotSettings _botSettings = botSettings.Value;
    private readonly CoreUpdaterSettings _updaterSettings = updaterSettings.Value;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly IWebRequestService _webService = webService;
    private readonly TimeProvider _timeProvider = timeProvider;
    private DateTimeOffset _lastAzzyUpdateNotificationTime = DateTimeOffset.MinValue;
    private string _lastOnlineVersion = string.Empty;
    private int _azzyNotifyCounter;
    private readonly Uri _latestUrl = new("https://github.com/Sella-GH/AzzyBot/releases/latest");
    private readonly Uri _latestApiUrl = new("https://api.github.com/repos/Sella-GH/AzzyBot/releases/latest");
    private readonly Uri _previewApiUrl = new("https://api.github.com/repos/Sella-GH/AzzyBot/releases");

    private readonly Dictionary<string, string> _headers = new(1, StringComparer.Ordinal)
    {
        ["User-Agent"] = SoftwareSharedUtils.GetAppName
    };

    public IReadOnlyDictionary<string, string> GitHubHeaders
        => _headers;

    public async Task CheckForAzzyUpdatesAsync(CancellationToken cancellationToken = default)
    {
        string localVersion = SoftwareSharedUtils.GetAppVersion;
        bool isPreview = localVersion.Contains("-preview", StringComparison.OrdinalIgnoreCase);

        Uri url = (isPreview) ? _previewApiUrl : _latestApiUrl;
        WebRequestOptions options = new() { AcceptJson = true };
        string? body = await _webService.GetWebAsync(url, _headers, options, cancellationToken);
        if (string.IsNullOrEmpty(body))
        {
            _logger.OnlineVersionEmpty();
            return;
        }

        AzzyUpdate? update = (isPreview)
            ? JsonSerializer.Deserialize(body, JsonSourceGen.Default.ListAzzyUpdate)?[0]
            : JsonSerializer.Deserialize(body, JsonSourceGen.Default.AzzyUpdate);

        if (update is null)
        {
            _logger.OnlineVersionUnserializable();
            return;
        }

        await _dbActions.UpdateAzzyBotLastUpdateCheckAsync(cancellationToken);

        string onlineVersion = update.Name;
        if (string.Equals(localVersion, onlineVersion, StringComparison.OrdinalIgnoreCase))
            return;

        if (!DateTimeOffset.TryParse(update.CreatedAt, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out DateTimeOffset releaseDate))
            releaseDate = _timeProvider.GetLocalNow();

        await SendUpdateMessageAsync(onlineVersion, releaseDate, update.Body);
    }

    private async Task SendUpdateMessageAsync(string updateVersion, DateTimeOffset releaseDate, string changelog)
    {
        if (!string.Equals(_lastOnlineVersion, updateVersion, StringComparison.OrdinalIgnoreCase))
        {
            _lastAzzyUpdateNotificationTime = DateTimeOffset.MinValue;
            _azzyNotifyCounter = 0;
        }

        if (!FormattingSharedUtils.CheckUpdateNotification(_azzyNotifyCounter, in _lastAzzyUpdateNotificationTime, _timeProvider.GetUtcNow()))
            return;

        _lastAzzyUpdateNotificationTime = _timeProvider.GetUtcNow();
        _lastOnlineVersion = updateVersion;
        _azzyNotifyCounter++;

        _logger.UpdateAvailable(updateVersion);

        List<DiscordEmbed> embeds =
        [
            with(3),
            EmbedBuilder.BuildAzzyUpdatesAvailableEmbed(updateVersion, in releaseDate, _latestUrl)
        ];

        if (_updaterSettings.DisplayChangelog && !string.IsNullOrEmpty(changelog))
            embeds.Add(EmbedBuilder.BuildAzzyUpdatesChangelogEmbed(changelog, _latestUrl));

        if (_updaterSettings.DisplayInstructions)
            embeds.Add(EmbedBuilder.BuildAzzyUpdatesInstructionsEmbed());

        DiscordGuild? discordGuild = _botService.GetDiscordGuild();
        if (discordGuild is null)
        {
            _logger.DiscordItemNotFound(nameof(DiscordGuild), _botSettings.ServerId);
            return;
        }

        ulong channelId = _botSettings.NotificationChannelId;
        if (channelId is 0)
        {
            DiscordChannel? discordChannel = await discordGuild.GetSystemChannelAsync();
            if (discordChannel is null)
            {
                _logger.DiscordItemNotFound(nameof(DiscordChannel), _botSettings.ServerId);
                return;
            }

            channelId = discordChannel.Id;
        }

        await _botService.SendMessageAsync(channelId, embeds: embeds);
    }
}
