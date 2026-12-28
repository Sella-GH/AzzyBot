using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Text.Json;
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

public sealed class AzuraCastUpdateService(IAzuraCastApiService azuraCastApiService, IDbActions dbActions, IDiscordBotService botService, IUpdaterService updaterService, IWebRequestService webRequest, TimeProvider timeProvider) : IAzuraCastUpdateService
{
    private readonly IAzuraCastApiService _azuraCastApiService = azuraCastApiService;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly IUpdaterService _updaterService = updaterService;
    private readonly IWebRequestService _webRequest = webRequest;
    private readonly TimeProvider _timeProvider = timeProvider;

    public Task CheckForAzuraCastUpdatesAsync(AzuraCastEntity azuraCast, bool forced = false)
    {
        ArgumentNullException.ThrowIfNull(azuraCast);

        return CheckForAzuraCastUpdatesCoreAsync(azuraCast, forced);
    }

    [SuppressMessage("Style", "RUL0013:A catch names the exceptions that it handles", Justification = "Which types the request and the message can throw is not settled, so the catch keeps taking what it takes today (2026-12-28).")]
    private async Task CheckForAzuraCastUpdatesCoreAsync(AzuraCastEntity azuraCast, bool forced)
    {
        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForInstance(azuraCast);

        string? body;
        try
        {
            body = await _azuraCastApiService.GetUpdatesAsync(baseUrl, apiKey);
            if (string.IsNullOrEmpty(body))
            {
                await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"I don't have the permission to access the **administrative updates** endpoint.\n{_azuraCastApiService.AzuraCastPermissionsWiki}");
                return;
            }
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            // The server is probably down or something, check if user has uptime monitoring enabled.
            // If yes then just exit silently.
            if (azuraCast.Checks.ServerStatus)
                return;

            // If no we notify the user that something went wrong.
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"Failed to check for updates: {exception.Message}");
            return;
        }

        AzuraUpdate? update;
        try
        {
            update = JsonSerializer.Deserialize(body, JsonSourceGen.Default.AzuraUpdate);
        }
        catch (JsonException exception)
        {
            AzuraUpdateError? updateError = JsonSerializer.Deserialize(body, JsonSourceGen.Default.AzuraUpdateError) ?? throw new InvalidOperationException($"Failed to deserialise body: {body}.", exception);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"Failed to check for updates: {updateError.FormattedMessage}");
            return;
        }

        if (update is null)
        {
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"I don't have the permission to access the **administrative updates** endpoint.\n{_azuraCastApiService.AzuraCastPermissionsWiki}");
            return;
        }

        if (!update.NeedsReleaseUpdate && !update.NeedsRollingUpdate)
        {
            AzuraCastChecksUpdate resetUpdate = new() { UpdateNotificationCounter = 0, UpdateLastUpdateCheck = true };
            await _dbActions.UpdateAzuraCastChecksAsync(azuraCast.Guild.UniqueId, resetUpdate);
            return;
        }

        AzuraCastChecksEntity checks = azuraCast.Checks;
        if (!forced && !FormattingSharedUtils.CheckUpdateNotification(checks.UpdateNotificationCounter, checks.LastUpdateCheck, _timeProvider.GetUtcNow()))
            return;

        AzuraCastChecksUpdate checksUpdate = new() { UpdateNotificationCounter = checks.UpdateNotificationCounter + 1, UpdateLastUpdateCheck = true };
        await _dbActions.UpdateAzuraCastChecksAsync(azuraCast.Guild.UniqueId, checksUpdate);

        List<DiscordEmbed> embeds =
        [
            with(2),
            EmbedBuilder.BuildAzuraCastUpdatesAvailableEmbed(update)
        ];

        if (azuraCast.Checks.UpdatesShowChangelog)
        {
            string? onlineChangelog = null;
            if (update.NeedsReleaseUpdate)
            {
                onlineChangelog = await _webRequest.GetWebAsync(new(UriStrings.AzuraCastStableRawUrl), _updaterService.GitHubHeaders);
                if (!string.IsNullOrEmpty(onlineChangelog))
                    onlineChangelog = onlineChangelog.Split("---")[1];
            }

            embeds.Add(EmbedBuilder.BuildAzuraCastUpdatesChangelogEmbed(update.NeedsRollingUpdate, onlineChangelog));
        }

        await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, embeds: embeds);
    }
}
