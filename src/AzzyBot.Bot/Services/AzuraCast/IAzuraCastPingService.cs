using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Data.Entities;

namespace AzzyBot.Bot.Services.AzuraCast;

internal interface IAzuraCastPingService
{
    /// <summary>
    /// Asks the instance for its status and stores whether it is online.
    /// </summary>
    /// <param name="azuraCast">The instance with its preferences and its guild.</param>
    /// <param name="announcesOutage">Whether the outages channel gets a message when the instance does not answer.</param>
    /// <param name="cancellationToken">Stops the request.</param>
    /// <returns><see langword="true"/> when the instance answered with its status.</returns>
    Task<bool> PingInstanceAsync(AzuraCastEntity azuraCast, bool announcesOutage = true, CancellationToken cancellationToken = default);
}
