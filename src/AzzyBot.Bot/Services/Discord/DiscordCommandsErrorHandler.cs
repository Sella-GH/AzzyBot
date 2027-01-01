using System;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Services.AzuraCast;

using DSharpPlus.Commands;
using DSharpPlus.Commands.EventArgs;
using DSharpPlus.Commands.Exceptions;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Exceptions;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Services.Discord;

internal sealed class DiscordCommandsErrorHandler(ILogger<DiscordCommandsErrorHandler> logger, IDiscordBotService botService, TimeProvider timeProvider)
{
    private readonly ILogger<DiscordCommandsErrorHandler> _logger = logger;
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    public Task CommandErroredAsync(CommandsExtension extension, CommandErroredEventArgs e)
    {
        ArgumentNullException.ThrowIfNull(extension);
        ArgumentNullException.ThrowIfNull(e);

        return CommandErroredCoreAsync(e);
    }

    private async Task CommandErroredCoreAsync(CommandErroredEventArgs e)
    {
        _logger.CommandsError();
        _logger.CommandsErrorType(e.Exception);

        Exception exception = e.Exception;
        DateTimeOffset now = _timeProvider.GetLocalNow();

        if (e.Context is not SlashCommandContext slashContext)
        {
            await _botService.LogExceptionAsync(exception, now);
            return;
        }

        switch (exception)
        {
            case ChecksFailedException checksFailed:
                await _botService.RespondToChecksExceptionAsync(checksFailed, slashContext);
                break;

            // The converter of addresses returns no value for one that it refuses, and every other failure holds an exception.
            case ArgumentParseException { ConversionResult.Error: null } parseException when parseException.Parameter.Type == typeof(Uri):
                await _botService.RespondToInvalidAddressAsync(parseException.Parameter.Name, slashContext);
                break;

            case AzuraCastRequestException requestException:
                await _botService.RespondToRequestExceptionAsync(requestException, slashContext);
                break;

            case DiscordException discordException:
                await _botService.LogExceptionAsync(exception, now, slashContext, discordException.JsonMessage);
                break;

            default:
                await _botService.LogExceptionAsync(exception, now, slashContext);
                break;
        }
    }
}
