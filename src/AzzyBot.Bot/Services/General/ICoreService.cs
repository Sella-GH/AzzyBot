using System.Collections.Generic;
using System.Threading.Tasks;

using AzzyBot.Bot.Structs.General;
using AzzyBot.Data.Entities;

namespace AzzyBot.Bot.Services.General;

public interface ICoreService
{
    Task<IReadOnlyDictionary<GuildEntity, AzzyInactiveGuild>> CheckUnusedGuildsAsync();
    Task<int> DeleteUnusedGuildsAsync(IReadOnlyDictionary<GuildEntity, AzzyInactiveGuild> guilds);
    Task<int> NotifyUnusedGuildsAsync(IReadOnlyDictionary<GuildEntity, AzzyInactiveGuild> guilds);
}
