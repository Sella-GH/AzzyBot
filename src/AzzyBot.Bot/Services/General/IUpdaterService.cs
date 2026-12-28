using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;

namespace AzzyBot.Bot.Services.General;

public interface IUpdaterService
{
    IReadOnlyDictionary<string, string> GitHubHeaders { get; }
    Task CheckForAzzyUpdatesAsync(CancellationToken cancellationToken = default);
}
