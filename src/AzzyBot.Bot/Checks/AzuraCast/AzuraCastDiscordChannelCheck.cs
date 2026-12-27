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
/// Represents a context check that validates whether a Discord command is executed in the correct channel based on
/// the specified AzuraCast station preferences.
/// </summary>
/// <remarks>
/// This check ensures that specific commands are executed in the appropriate Discord channel as defined in the AzuraCast
/// station preferences. If the command is executed in an incorrect channel, the check returns the expected channel ID and fails.
/// </remarks>
public sealed class AzuraCastDiscordChannelCheck(ILogger<AzuraCastDiscordChannelCheck> logger, IDbActions dbActions) : IContextCheck<AzuraCastDiscordChannelCheckAttribute>
{
    private readonly ILogger<AzuraCastDiscordChannelCheck> _logger = logger;
    private readonly IDbActions _dbActions = dbActions;

    public async ValueTask<string?> ExecuteCheckAsync(AzuraCastDiscordChannelCheckAttribute attribute, CommandContext context)
    {
        ArgumentNullException.ThrowIfNull(attribute);
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild);
        ArgumentNullException.ThrowIfNull(context.Channel);

        if (context is SlashCommandContext slashContext && slashContext.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            await context.DeferResponseAsync();

        int stationId = Convert.ToInt32(context.Arguments.SingleOrDefault(static o => string.Equals(o.Key.Name, "station", StringComparison.Ordinal) && o.Value is not null).Value, CultureInfo.InvariantCulture);
        AzuraCastStationPreferencesEntity? preferences = await _dbActions.ReadAzuraCastStationPreferencesAsync(context.Guild.Id, stationId);
        if (preferences is null)
        {
            _logger.DatabaseAzuraCastStationPreferencesNotFound(context.Guild.Id, 0, stationId);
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
