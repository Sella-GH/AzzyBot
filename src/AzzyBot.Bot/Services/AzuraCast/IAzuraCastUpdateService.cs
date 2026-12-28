using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Data.Entities;

namespace AzzyBot.Bot.Services.AzuraCast;

internal interface IAzuraCastUpdateService
{
    Task CheckForAzuraCastUpdatesAsync(AzuraCastEntity azuraCast, bool forced = false, CancellationToken cancellationToken = default);
}
