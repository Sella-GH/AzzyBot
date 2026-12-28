using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Structs.General;
using AzzyBot.Data.Entities;

namespace AzzyBot.Bot.Services.General;

internal interface ICoreService
{
    Task<IReadOnlyDictionary<GuildEntity, AzzyInactiveGuild>> CheckUnusedGuildsAsync(CancellationToken cancellationToken = default);
    Task<int> DeleteUnusedGuildsAsync(IReadOnlyDictionary<GuildEntity, AzzyInactiveGuild> guilds, CancellationToken cancellationToken = default);
    Task<int> NotifyUnusedGuildsAsync(IReadOnlyDictionary<GuildEntity, AzzyInactiveGuild> guilds, CancellationToken cancellationToken = default);
}
