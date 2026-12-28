using System;
using System.Threading.Tasks;

using DSharpPlus;
using DSharpPlus.Exceptions;

namespace AzzyBot.Bot.Services.Discord;

internal sealed class DiscordErrorsHandler(IDiscordBotService botService, TimeProvider timeProvider) : IClientErrorHandler
{
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    public ValueTask HandleEventHandlerError(string name, Exception exception, Delegate invokedDelegate, object sender, object args)
    {
        ArgumentNullException.ThrowIfNull(exception);

        return HandleEventHandlerErrorCoreAsync(exception);
    }

    private async ValueTask HandleEventHandlerErrorCoreAsync(Exception exception)
    {
        if (_botService is null)
            return;

        DateTimeOffset now = _timeProvider.GetLocalNow();

        switch (exception)
        {
            case RateLimitException:
                break;

            case BadRequestException:
            case NotFoundException:
            case RequestSizeException:
            case ServerErrorException:
            case UnauthorizedException:
                await _botService.LogExceptionAsync(exception, now);
                break;

            default:
                if (exception is not DiscordException discordException)
                {
                    await _botService.LogExceptionAsync(exception, now);
                    break;
                }

                await _botService.LogExceptionAsync(exception, now, jsonMessage: discordException.JsonMessage);
                break;
        }
    }

    public async ValueTask HandleGatewayError(Exception exception)
        => await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
}
