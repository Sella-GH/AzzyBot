using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Data.Entities;

namespace AzzyBot.Bot.Services.AzuraCast;

internal interface IAzuraCastFileService
{
    Task CheckForFileChangesAsync(AzuraCastStationEntity station, CancellationToken cancellationToken = default);
}
