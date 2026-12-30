using System;
using System.Net.Http;
using System.Security.Authentication;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Settings;
using AzzyBot.Core.Services.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Models.General;
using AzzyBot.Data.Services.General;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Services.AzuraCast;

internal sealed class AzuraCastPingService(ILogger<AzuraCastPingService> logger, IAzuraCastApiService azuraCast, IDbActions dbActions, IDiscordBotService discordBotService) : IAzuraCastPingService
{
    private readonly ILogger<AzuraCastPingService> _logger = logger;
    private readonly IAzuraCastApiService _azuraCast = azuraCast;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = discordBotService;

    public Task<bool> PingInstanceAsync(AzuraCastEntity azuraCast, bool announcesOutage = true, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(azuraCast);

        return PingInstanceCoreAsync(azuraCast, announcesOutage, cancellationToken);
    }

    private async Task<bool> PingInstanceCoreAsync(AzuraCastEntity azuraCast, bool announcesOutage, CancellationToken cancellationToken)
    {
        Uri uri = new(Crypto.Decrypt(azuraCast.BaseUrl));
        AzuraStatus? status = null;
        try
        {
            status = await _azuraCast.GetInstanceStatusAsync(uri, cancellationToken);
        }
        catch (InvalidOperationException) when (!announcesOutage)
        {
            // Something else than AzuraCast answers at this address, so the instance is not back.
        }
        catch (Exception exception) when (exception is HttpRequestException || (exception is OperationCanceledException && !cancellationToken.IsCancellationRequested))
        {
            string message = $"AzuraCast instance **{uri}** is **down**!";
            PrivateHostException? refusal = PrivateHostException.Find(exception);
            if (refusal is not null)
            {
                // The guard has logged the refused address for the operator, and the members of the server must not learn it.
                _logger.BackgroundServiceInstanceStatus(azuraCast.GuildId, azuraCast.Id, "offline, because the address of its host is not public");
                message = $"AzuraCast instance **{uri}** counts as **down**, because the address of `{refusal.Host}` is not public and I do not connect to it. If your AzuraCast installation runs in the same network as the bot, the operator of the bot has to allow it with `{nameof(AzzyBotSettings.AllowedPrivateHosts)}` in the settings file and restart the bot.";
            }
            else if (exception.InnerException is AuthenticationException)
            {
                _logger.BackgroundServiceInstanceStatus(azuraCast.GuildId, azuraCast.Id, "invalid because of a self-signed certificate");
                message = $"The certificate for AzuraCast instance **{uri}** is self-signed and therefore not valid!\nYou need a valid HTTPS certificate for your AzuraCast instance so I can safely connect to it.";
            }
            // Because somebody actually managed it to provide a malformed URL...
            else if (!string.Equals(uri.OriginalString, uri.GetLeftPart(UriPartial.Authority), StringComparison.OrdinalIgnoreCase))
            {
                _logger.BackgroundServiceInstanceStatus(azuraCast.GuildId, azuraCast.Id, "invalid because of malformed url");
                message = $"I am **unable to establish a connection** to your AzuraCast instance **{uri}**! Make sure you only provide the URL to your instance (e.g. https://demo.azuracast.com) without anything behind!";
            }
            else
            {
                _logger.BackgroundServiceInstanceStatus(azuraCast.GuildId, azuraCast.Id, "offline");
            }

            await _dbActions.UpdateAzuraCastAsync(azuraCast.Guild.UniqueId, isOnline: false, cancellationToken: cancellationToken);
            if (announcesOutage)
                await _botService.SendMessageAsync(azuraCast.Preferences.OutagesChannelId, message);
        }

        if (status is not null)
        {
            _logger.BackgroundServiceInstanceStatus(azuraCast.GuildId, azuraCast.Id, "online");

            if (!azuraCast.IsOnline)
            {
                // The message is sent only while the row says offline, so a stop must not come between the two.
                await _dbActions.UpdateAzuraCastAsync(azuraCast.Guild.UniqueId, isOnline: true, cancellationToken: CancellationToken.None);
                await _botService.SendMessageAsync(azuraCast.Preferences.OutagesChannelId, $"AzuraCast instance **{uri}** is **up** again!");
            }
        }
        else
        {
            _logger.BackgroundServiceInstanceStatus(azuraCast.GuildId, azuraCast.Id, "unknown or offline");
        }

        AzuraCastChecksUpdate checksUpdate = new() { UpdateLastServerStatusCheck = true };
        await _dbActions.UpdateAzuraCastChecksAsync(azuraCast.Guild.UniqueId, checksUpdate, cancellationToken);

        return status is not null;
    }
}
