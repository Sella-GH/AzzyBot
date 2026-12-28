using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;

using DSharpPlus.Entities;

namespace AzzyBot.Data.Services.General;

public interface IDbMaintenance
{
    Task CleanupLeftoverGuildsAsync(IAsyncEnumerable<DiscordGuild> guilds, CancellationToken cancellationToken = default);
}
