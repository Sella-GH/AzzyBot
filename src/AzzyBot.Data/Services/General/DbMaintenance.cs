using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Data.Logging.General;

using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Data.Services.General;

public sealed class DbMaintenance(ILogger<DbMaintenance> logger, IDbActions dbActions) : IDbMaintenance
{
    private readonly ILogger<DbMaintenance> _logger = logger;
    private readonly IDbActions _dbActions = dbActions;

    public async Task CleanupLeftoverGuildsAsync(IAsyncEnumerable<DiscordGuild> guilds, CancellationToken cancellationToken = default)
    {
        _logger.DatabaseOrphanedGuildsStart();

        IEnumerable<ulong> removedGuilds = await _dbActions.DeleteGuildsAsync(guilds, cancellationToken);
        await _dbActions.UpdateAzzyBotLastDatabaseCleanupAsync(cancellationToken);

        _logger.DatabaseOrphanedGuildsComplete(removedGuilds.Count());
    }
}
