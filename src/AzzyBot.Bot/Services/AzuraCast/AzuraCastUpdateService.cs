using System;
using System.Collections.Generic;
using System.Net.Http;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Resources;
using AzzyBot.Bot.Serialization.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Models.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Services.AzuraCast;

internal sealed class AzuraCastUpdateService(IAzuraCastApiService azuraCastApiService, IDbActions dbActions, IDiscordBotService botService, IUpdaterService updaterService, IWebRequestService webRequest, TimeProvider timeProvider) : IAzuraCastUpdateService
{
    private readonly IAzuraCastApiService _azuraCastApiService = azuraCastApiService;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly IUpdaterService _updaterService = updaterService;
    private readonly IWebRequestService _webRequest = webRequest;
    private readonly TimeProvider _timeProvider = timeProvider;

    public Task CheckForAzuraCastUpdatesAsync(AzuraCastEntity azuraCast, bool forced = false, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(azuraCast);

        return CheckForAzuraCastUpdatesCoreAsync(azuraCast, forced, cancellationToken);
    }

    private async Task CheckForAzuraCastUpdatesCoreAsync(AzuraCastEntity azuraCast, bool forced, CancellationToken cancellationToken)
    {
        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForInstance(azuraCast);

        string? body;
        try
        {
            body = await _azuraCastApiService.GetUpdatesAsync(baseUrl, apiKey, cancellationToken);
        }
        catch (AzuraCastRequestException exception)
        {
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"Failed to check for updates: {exception.DescribeForUser()}");
            return;
        }
        catch (Exception exception) when (exception is HttpRequestException or InvalidOperationException or NotSupportedException or FormatException || (exception is OperationCanceledException && !cancellationToken.IsCancellationRequested))
        {
            // The server is probably down or something, check if user has uptime monitoring enabled.
            // If yes then just exit silently.
            if (azuraCast.Checks.ServerStatus)
                return;

            // If no we notify the user that something went wrong.
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"Failed to check for updates: {exception.Message}");
            return;
        }

        if (string.IsNullOrEmpty(body))
        {
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"I don't have the permission to access the **administrative updates** endpoint.\n{_azuraCastApiService.AzuraCastPermissionsGuide}");
            return;
        }

        AzuraUpdate? update;
        try
        {
            update = JsonSerializer.Deserialize(body, JsonSourceGen.Default.AzuraUpdate);
        }
        catch (JsonException exception)
        {
            AzuraUpdateError? updateError = JsonSerializer.Deserialize(body, JsonSourceGen.Default.AzuraUpdateError) ?? throw new InvalidOperationException($"The answer of the updates endpoint is neither an {nameof(AzuraUpdate)} nor an {nameof(AzuraUpdateError)}.", exception);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"Failed to check for updates: {updateError.FormattedMessage}");
            return;
        }

        if (update is null)
        {
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"I don't have the permission to access the **administrative updates** endpoint.\n{_azuraCastApiService.AzuraCastPermissionsGuide}");
            return;
        }

        if (!update.NeedsReleaseUpdate && !update.NeedsRollingUpdate)
        {
            AzuraCastChecksUpdate resetUpdate = new() { UpdateNotificationCounter = 0, UpdateLastUpdateCheck = true };
            await _dbActions.UpdateAzuraCastChecksAsync(azuraCast.Guild.UniqueId, resetUpdate, cancellationToken);
            return;
        }

        AzuraCastChecksEntity checks = azuraCast.Checks;
        if (!forced && !FormattingSharedUtils.CheckUpdateNotification(checks.UpdateNotificationCounter, checks.LastUpdateCheck, _timeProvider.GetUtcNow()))
            return;

        List<DiscordEmbed> embeds =
        [
            with(2),
            AzuraCastInstanceEmbeds.BuildAzuraCastUpdatesAvailableEmbed(update)
        ];

        if (azuraCast.Checks.UpdatesShowChangelog)
        {
            string? onlineChangelog = null;
            if (update.NeedsReleaseUpdate)
            {
                onlineChangelog = await _webRequest.GetWebAsync(new(UriStrings.AzuraCastStableRawUrl), _updaterService.GitHubHeaders, cancellationToken: cancellationToken);
                if (!string.IsNullOrEmpty(onlineChangelog))
                    onlineChangelog = onlineChangelog.Split("---")[1];
            }

            embeds.Add(AzuraCastInstanceEmbeds.BuildAzuraCastUpdatesChangelogEmbed(update.NeedsRollingUpdate, onlineChangelog));
        }

        await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, embeds: embeds);

        // Recorded after the message, so that a stop before it does not count as a notification.
        AzuraCastChecksUpdate checksUpdate = new() { UpdateNotificationCounter = checks.UpdateNotificationCounter + 1, UpdateLastUpdateCheck = true };
        await _dbActions.UpdateAzuraCastChecksAsync(azuraCast.Guild.UniqueId, checksUpdate, CancellationToken.None);
    }
}
