using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Data.Entities;

namespace AzzyBot.Bot.Services.AzuraCast;

public interface IAzuraCastPingService
{
    Task PingInstanceAsync(AzuraCastEntity azuraCast, CancellationToken cancellationToken = default);
}
