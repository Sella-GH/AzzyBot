using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;

using DSharpPlus.Commands;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Services.AzuraCast;

/// <summary>
/// Reads what a command needs of AzuraCast, and answers the command when it is not there.
/// The logger is that of the caller, so that the log names the command group.
/// </summary>
internal interface IAzuraCastLookupService
{
    /// <summary>
    /// Reads the AzuraCast instance of the guild with its preferences, which name the channel for the notices.
    /// </summary>
    /// <returns><see langword="null"/> when the guild has none, and the command is then answered.</returns>
    Task<AzuraCastEntity?> ReadInstanceAsync(CommandContext context, ILogger logger, ulong guildId, AzuraCastIncludes includes = AzuraCastIncludes.None, CancellationToken cancellationToken = default);

    /// <summary>
    /// Finds a station among the loaded stations of the instance.
    /// </summary>
    /// <returns><see langword="null"/> when the instance has no such station, and the command is then answered.</returns>
    Task<AzuraCastStationEntity?> FindStationAsync(CommandContext context, ILogger logger, ulong guildId, AzuraCastEntity azuraCast, int stationId);
}
