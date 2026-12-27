using System;
using System.Collections.Generic;
using System.Net.Http;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Core.Services.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Autocompletes.AzuraCast;

public sealed class AzuraCastSystemLogAutocomplete(ILogger<AzuraCastSystemLogAutocomplete> logger, IAzuraCastApiService azuraCastApi, ICronJobManager cronJobManager, IDbActions dbActions, IDiscordBotService botService) : IAutoCompleteProvider
{
    private readonly ILogger<AzuraCastSystemLogAutocomplete> _logger = logger;
    private readonly IAzuraCastApiService _azuraCastApi = azuraCastApi;
    private readonly ICronJobManager _cronJobManager = cronJobManager;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;

    public ValueTask<IEnumerable<DiscordAutoCompleteChoice>> AutoCompleteAsync(AutoCompleteContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return AutoCompleteCoreAsync(context, context.Guild);
    }

    private async ValueTask<IEnumerable<DiscordAutoCompleteChoice>> AutoCompleteCoreAsync(AutoCompleteContext context, DiscordGuild guild)
    {
        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guild.Id);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guild.Id);
            return [];
        }

        if (!azuraCast.IsOnline)
            return [];

        Uri baseUrl = new(Crypto.Decrypt(azuraCast.BaseUrl));
        string apiKey = Crypto.Decrypt(azuraCast.AdminApiKey);
        AzuraSystemLogs? systemLogs;
        try
        {
            systemLogs = await _azuraCastApi.GetSystemLogsAsync(baseUrl, apiKey);
            if (systemLogs is null)
            {
                await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"I don't have the permission to access the administrative **system logs** endpoint.\n{_azuraCastApi.AzuraCastPermissionsWiki}");
                return [];
            }
        }
        catch (Exception exception) when (exception is HttpRequestException or InvalidOperationException)
        {
            _cronJobManager.RunAzuraStatusPingJob(azuraCast);
            return [];
        }

        string? search = context.UserInput;
        List<DiscordAutoCompleteChoice> results = [with(25)];
        foreach (AzuraSystemLogEntry log in systemLogs.Logs)
        {
            if (results.Count is 25)
                break;

            if (!string.IsNullOrWhiteSpace(search) && !log.Name.Contains(search, StringComparison.OrdinalIgnoreCase))
                continue;

            results.Add(new(log.Name, log.Key));
        }

        return results;
    }
}
