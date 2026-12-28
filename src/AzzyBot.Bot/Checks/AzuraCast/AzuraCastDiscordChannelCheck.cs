using System;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Checks.AzuraCast;

/// <summary>
/// Fails a command that runs outside the channel which the AzuraCast station preferences name, and returns that channel ID.
/// </summary>
public sealed class AzuraCastDiscordChannelCheck(ILogger<AzuraCastDiscordChannelCheck> logger, IDbActions dbActions) : IContextCheck<AzuraCastDiscordChannelCheckAttribute>
{
    private readonly ILogger<AzuraCastDiscordChannelCheck> _logger = logger;
    private readonly IDbActions _dbActions = dbActions;

    public ValueTask<string?> ExecuteCheckAsync(AzuraCastDiscordChannelCheckAttribute attribute, CommandContext context)
    {
        ArgumentNullException.ThrowIfNull(attribute);
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));
        ArgumentNullException.ThrowIfNull(context.Channel, nameof(context));

        return ExecuteCheckCoreAsync(context, context.Guild);
    }

    private async ValueTask<string?> ExecuteCheckCoreAsync(CommandContext context, DiscordGuild guild)
    {
        if (context is SlashCommandContext slashContext && slashContext.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            await context.DeferResponseAsync();

        int stationId = Convert.ToInt32(context.Arguments.SingleOrDefault(static o => string.Equals(o.Key.Name, "station", StringComparison.Ordinal) && o.Value is not null).Value, CultureInfo.InvariantCulture);
        AzuraCastStationPreferencesEntity? preferences = await _dbActions.ReadAzuraCastStationPreferencesAsync(guild.Id, stationId);
        if (preferences is null)
        {
            _logger.DatabaseAzuraCastStationPreferencesNotFound(guild.Id, 0, stationId);
            return "AzuraCast station preferences not found";
        }

        ulong channelId;
        switch (context.Command.FullName)
        {
            case "music search-song":
                channelId = preferences.RequestsChannelId;
                break;

            case "music upload-files":
                channelId = preferences.FileUploadChannelId;
                break;

            default:
                return null;
        }

        return (context.Channel.Id != channelId) ? channelId.ToString(CultureInfo.InvariantCulture) : null;
    }
}
