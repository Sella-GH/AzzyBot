using System;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging;
using AzzyBot.Bot.Services.Interfaces;

using DSharpPlus.Commands;
using DSharpPlus.Commands.EventArgs;
using DSharpPlus.Commands.Exceptions;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Exceptions;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Services.DiscordEvents;

public sealed class DiscordCommandsErrorHandler(ILogger<DiscordCommandsErrorHandler> logger, IDiscordBotService botService)
{
    private readonly ILogger<DiscordCommandsErrorHandler> _logger = logger;
    private readonly IDiscordBotService _botService = botService;

    public async Task CommandErroredAsync(CommandsExtension c, CommandErroredEventArgs e)
    {
        ArgumentNullException.ThrowIfNull(c);
        ArgumentNullException.ThrowIfNull(e);

        _logger.CommandsError();
        _logger.CommandsErrorType(e.Exception);

        Exception ex = e.Exception;
        DateTimeOffset now = DateTimeOffset.Now;

        if (e.Context is not SlashCommandContext slashContext)
        {
            await _botService.LogExceptionAsync(ex, now);
            return;
        }

        // Discord shows the options of the command with its response
        await _botService.DeleteResponseWithKeyAsync(slashContext);

        switch (ex)
        {
            case ChecksFailedException checksFailed:
                await _botService.RespondToChecksExceptionAsync(checksFailed, slashContext);
                break;

            // The converter of addresses returns no value for one that it refuses, and every other failure holds an exception
            case ArgumentParseException { ConversionResult.Error: null } parseException when parseException.Parameter.Type == typeof(Uri):
                await _botService.RespondToInvalidAddressAsync(parseException.Parameter.Name, slashContext);
                break;

            case DiscordException:
                await _botService.LogExceptionAsync(ex, now, slashContext, ((DiscordException)e.Exception).JsonMessage);
                break;

            default:
                await _botService.LogExceptionAsync(ex, now, slashContext);
                break;
        }
    }
}
