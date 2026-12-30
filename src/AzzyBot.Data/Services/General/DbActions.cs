using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Core.Services.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Extensions.General;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Models.General;

using DSharpPlus.Entities;

using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.ChangeTracking;
using Microsoft.EntityFrameworkCore.Metadata;
using Microsoft.Extensions.Logging;

namespace AzzyBot.Data.Services.General;

public sealed class DbActions(ILogger<DbActions> logger, IDbContextFactory<AzzyDbContext> dbContextFactory, TimeProvider timeProvider) : IDbActions
{
    private readonly ILogger<DbActions> _logger = logger;
    private readonly IDbContextFactory<AzzyDbContext> _dbContextFactory = dbContextFactory;
    private readonly TimeProvider _timeProvider = timeProvider;

    private async Task HandleConcurrencyExceptionAsync(IReadOnlyList<EntityEntry> entries, CancellationToken cancellationToken)
    {
        _logger.DatabaseConcurrencyHandlerEnter();

        foreach (EntityEntry entry in entries)
        {
            _logger.DatabaseConcurrencyEntry(entry.Entity.GetType().Name);

            PropertyValues proposedValues = entry.CurrentValues;
            PropertyValues? databaseValues = await entry.GetDatabaseValuesAsync(cancellationToken);
            if (databaseValues is null)
                continue;

            foreach (IProperty property in proposedValues.Properties)
            {
                object? proposedValue = proposedValues[property];
                object? databaseValue = databaseValues[property];
                _logger.DatabaseConcurrencyValues(property.Name, proposedValue, databaseValue);

                // Be safe and update the proposed value to the database value.
                proposedValues[property] = databaseValue;
            }

            entry.OriginalValues.SetValues(databaseValues);
        }

        _logger.DatabaseConcurrencyHandlerExit();
    }

    /// <summary>
    /// Stores the instance of a server and returns whether it did. It stores nothing for a server that has an instance or does not exist.
    /// </summary>
    public Task<bool> CreateAzuraCastAsync(ulong guildId, AzuraCastSetup setup, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(setup);
        ArgumentNullException.ThrowIfNull(setup.BaseUrl, nameof(setup));

        return CreateAzuraCastCoreAsync(guildId, setup, cancellationToken);
    }

    private async Task<bool> CreateAzuraCastCoreAsync(ulong guildId, AzuraCastSetup setup, CancellationToken cancellationToken)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        GuildEntity? guild = await dbContext.Guilds.SingleOrDefaultAsync(g => g.UniqueId == guildId, cancellationToken);
        if (guild is null)
        {
            _logger.DatabaseGuildNotFound(guildId);
            return false;
        }

        if (await dbContext.AzuraCast.AnyAsync(a => a.Guild.UniqueId == guildId, cancellationToken))
            return false;

        AzuraCastEntity azuraCast = new()
        {
            BaseUrl = Crypto.Encrypt(setup.BaseUrl.OriginalString),
            AdminApiKey = Crypto.Encrypt(setup.ApiKey),
            GuildId = guild.Id
        };

        azuraCast.Checks = new()
        {
            ServerStatus = setup.ServerStatus,
            Updates = setup.Updates,
            UpdatesShowChangelog = setup.Changelog,
            AzuraCastId = azuraCast.Id
        };

        azuraCast.Preferences = new()
        {
            InstanceAdminRoleId = setup.InstanceAdminGroup,
            NotificationChannelId = setup.NotificationId,
            OutagesChannelId = setup.OutagesId,
            AzuraCastId = azuraCast.Id
        };

        await dbContext.AzuraCast.AddAsync(azuraCast, cancellationToken);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException exception) when (exception.IsUniqueViolation)
        {
            return false;
        }

        return true;
    }

    /// <summary>
    /// Stores a new station and returns whether it did. It stores nothing for a number that is taken or a server without an instance.
    /// </summary>
    public Task<bool> CreateAzuraCastStationAsync(ulong guildId, AzuraCastStationSetup setup, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(setup);

        return CreateAzuraCastStationCoreAsync(guildId, setup, cancellationToken);
    }

    private async Task<bool> CreateAzuraCastStationCoreAsync(ulong guildId, AzuraCastStationSetup setup, CancellationToken cancellationToken)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastEntity? azuraCast = await dbContext.AzuraCast.SingleOrDefaultAsync(a => a.Guild.UniqueId == guildId, cancellationToken);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guildId);
            return false;
        }

        if (await dbContext.AzuraCastStations.AnyAsync(s => s.AzuraCast.Guild.UniqueId == guildId && s.StationId == setup.StationId, cancellationToken))
            return false;

        AzuraCastStationEntity station = new()
        {
            StationId = setup.StationId,
            ApiKey = (string.IsNullOrEmpty(setup.ApiKey)) ? string.Empty : Crypto.Encrypt(setup.ApiKey),
            LastSkipTime = DateTimeOffset.MinValue,
            LastRequestTime = DateTimeOffset.MinValue,
            AzuraCastId = azuraCast.Id
        };

        station.Checks = new()
        {
            FileChanges = setup.FileChanges,
            StationId = station.Id
        };

        station.Preferences = new()
        {
            FileUploadChannelId = setup.FileUploadId ?? 0,
            FileUploadPath = setup.FileUploadPath ?? string.Empty,
            RequestsChannelId = setup.RequestsId,
            ShowPlaylistInNowPlaying = setup.ShowPlaylist,
            StationAdminRoleId = setup.StationAdminGroup,
            StationDjRoleId = setup.StationDjGroup ?? 0,
            StationId = station.Id
        };

        await dbContext.AzuraCastStations.AddAsync(station, cancellationToken);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException exception) when (exception.IsUniqueViolation)
        {
            return false;
        }

        return true;
    }

    public Task CreateAzuraCastStationRequestAsync(ulong guildId, int stationId, string songId, bool isInternal = false, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(songId);

        return CreateAzuraCastStationRequestCoreAsync(guildId, stationId, songId, isInternal, cancellationToken);
    }

    private async Task CreateAzuraCastStationRequestCoreAsync(ulong guildId, int stationId, string songId, bool isInternal, CancellationToken cancellationToken)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastStationEntity? station = await dbContext.AzuraCastStations.SingleOrDefaultAsync(s => s.AzuraCast.Guild.UniqueId == guildId && s.StationId == stationId, cancellationToken);
        if (station is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(guildId, 0, stationId);
            return;
        }

        AzuraCastStationRequestEntity request = new()
        {
            SongId = songId,
            StationId = station.Id,
            Timestamp = _timeProvider.GetUtcNow(),
            IsInternal = isInternal
        };

        await dbContext.AzuraCastStationRequests.AddAsync(request, cancellationToken);
        await dbContext.SaveChangesAsync(cancellationToken);
    }

    public async Task CreateGuildAsync(ulong guildId, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        if (await dbContext.Guilds.AnyAsync(g => g.UniqueId == guildId, cancellationToken))
            return;

        GuildEntity guild = new() { UniqueId = guildId };
        await dbContext.Guilds.AddAsync(guild, cancellationToken);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException exception) when (exception.IsUniqueViolation)
        {
            // Somebody else stored the server in the meantime, which is all that the caller asks for.
        }
    }

    /// <summary>
    /// Checks and adds <see cref="DiscordGuild"/> to the database in which the bot is a member of.
    /// </summary>
    /// <param name="guilds">The list of <see cref="DiscordGuild"/> in which the bot is a member of.</param>
    /// <param name="cancellationToken">Stops the work.</param>
    /// <returns>An <see cref="IEnumerable{T}"/>with the added <see cref="DiscordGuild"/>s.</returns>
    public Task<IEnumerable<DiscordGuild>> CreateGuildsAsync(IReadOnlyDictionary<ulong, DiscordGuild> guilds, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(guilds);

        return CreateGuildsCoreAsync(guilds, cancellationToken);
    }

    private async Task<IEnumerable<DiscordGuild>> CreateGuildsCoreAsync(IReadOnlyDictionary<ulong, DiscordGuild> guilds, CancellationToken cancellationToken)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        HashSet<ulong> existingGuildIds = await dbContext.Guilds
            .Select(static g => g.UniqueId)
            .ToHashSetAsync(cancellationToken);

        List<GuildEntity> newGuilds = [.. guilds.Keys
            .Where(guild => !existingGuildIds.Contains(guild))
            .Select(static guild => new GuildEntity() { UniqueId = guild })];

        if (newGuilds.Count is 0)
            return [];

        await dbContext.Guilds.AddRangeAsync(newGuilds, cancellationToken);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException exception) when (exception.IsUniqueViolation)
        {
            // Somebody else stored one of the servers in the meantime, so none was stored here. The new run leaves that one out.
            return await CreateGuildsAsync(guilds, cancellationToken);
        }

        return newGuilds.Select(guild => guilds[guild.UniqueId]);
    }

    /// <summary>
    /// Stores the music settings of a server and returns whether it did. It stores nothing for a server that has some or does not exist.
    /// </summary>
    public async Task<bool> CreateMusicStreamingAsync(ulong guildId, ulong nowPlayingEmbedChannelId = 0, ulong nowPlayingEmbedMessageId = 0, int volume = 50, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        GuildEntity? guild = await dbContext.Guilds.SingleOrDefaultAsync(g => g.UniqueId == guildId, cancellationToken);
        if (guild is null)
        {
            _logger.DatabaseGuildNotFound(guildId);
            return false;
        }

        if (await dbContext.MusicStreaming.AnyAsync(m => m.Guild.UniqueId == guildId, cancellationToken))
            return false;

        MusicStreamingEntity musicStreaming = new()
        {
            NowPlayingEmbedChannelId = nowPlayingEmbedChannelId,
            NowPlayingEmbedMessageId = nowPlayingEmbedMessageId,
            Volume = volume,
            GuildId = guild.Id
        };

        await dbContext.MusicStreaming.AddAsync(musicStreaming, cancellationToken);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException exception) when (exception.IsUniqueViolation)
        {
            return false;
        }

        return true;
    }

    public async Task DeleteAzuraCastAsync(ulong guildId, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        await dbContext.AzuraCast.Where(a => a.Guild.UniqueId == guildId).ExecuteDeleteAsync(cancellationToken);
    }

    public async Task DeleteAzuraCastStationAsync(ulong guildId, int stationId, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        await dbContext.AzuraCastStations.Where(s => s.AzuraCast.Guild.UniqueId == guildId && s.StationId == stationId).ExecuteDeleteAsync(cancellationToken);
    }

    public async Task DeleteGuildAsync(ulong guildId, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        // One statement is all or nothing, and the database deletes what belongs to the server with its row.
        await dbContext.Guilds.Where(g => g.UniqueId == guildId).ExecuteDeleteAsync(cancellationToken);
    }

    /// <summary>
    /// Checks and deletes <see cref="DiscordGuild"/>s from the database in which the bot is no longer a member of.
    /// </summary>
    /// <param name="guilds">The list of <see cref="DiscordGuild"/>s in which the bot is a member of.</param>
    /// <param name="cancellationToken">Stops the work.</param>
    /// <returns>An <see cref="IEnumerable{T}"/>with the deleted <see cref="DiscordGuild"/> ids as a <see langword="ulong"/>.</returns>
    public Task<IEnumerable<ulong>> DeleteGuildsAsync(IAsyncEnumerable<DiscordGuild> guilds, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(guilds);

        return DeleteGuildsCoreAsync(guilds, cancellationToken);
    }

    private async Task<IEnumerable<ulong>> DeleteGuildsCoreAsync(IAsyncEnumerable<DiscordGuild> guilds, CancellationToken cancellationToken)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        HashSet<ulong> currentGuildIds = [];
        await foreach (DiscordGuild guild in guilds.WithCancellation(cancellationToken))
        {
            currentGuildIds.Add(guild.Id);
        }

        // DSharpPlus ends the list early when it is stopped, and every server that is missing from it would be deleted.
        cancellationToken.ThrowIfCancellationRequested();

        List<ulong> removedGuildIds = await dbContext.Guilds
            .Where(g => !currentGuildIds.Contains(g.UniqueId))
            .Select(static g => g.UniqueId)
            .ToListAsync(cancellationToken);

        if (removedGuildIds.Count is 0)
            return [];

        // One statement is all or nothing, and the database deletes what belongs to a server with its row.
        await dbContext.Guilds.Where(g => removedGuildIds.Contains(g.UniqueId)).ExecuteDeleteAsync(cancellationToken);

        return removedGuildIds;
    }

    public async Task DeleteMusicStreamingAsync(ulong guildId, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        await dbContext.MusicStreaming.Where(m => m.Guild.UniqueId == guildId).ExecuteDeleteAsync(cancellationToken);
    }

    public async Task<AzuraCastEntity?> ReadAzuraCastAsync(ulong guildId, AzuraCastIncludes includes = AzuraCastIncludes.None, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.AzuraCast
            .AsNoTracking()
            .Where(a => a.Guild.UniqueId == guildId)
            .IncludeIf(includes.HasFlag(AzuraCastIncludes.Checks), static q => q.Include(static a => a.Checks))
            .IncludeIf(includes.HasFlag(AzuraCastIncludes.Preferences), static q => q.Include(static a => a.Preferences))
            .IncludeIf(includes.HasFlag(AzuraCastIncludes.Stations), static q => q.Include(static a => a.Stations))
            .IncludeIf(includes.HasFlag(AzuraCastIncludes.Stations) && includes.HasFlag(AzuraCastIncludes.StationChecks), static q => q.Include(static a => a.Stations).ThenInclude(static s => s.Checks))
            .IncludeIf(includes.HasFlag(AzuraCastIncludes.Stations) && includes.HasFlag(AzuraCastIncludes.StationPreferences), static q => q.Include(static a => a.Stations).ThenInclude(static s => s.Preferences))
            .IncludeIf(includes.HasFlag(AzuraCastIncludes.Guild), static q => q.Include(static a => a.Guild))
            .SingleOrDefaultAsync(cancellationToken);
    }

    public async Task<IReadOnlyList<AzuraCastEntity>> ReadAzuraCastsAsync(AzuraCastIncludes includes = AzuraCastIncludes.None, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.AzuraCast
            .AsNoTracking()
            .IncludeIf(includes.HasFlag(AzuraCastIncludes.Checks), static q => q.Include(static a => a.Checks))
            .IncludeIf(includes.HasFlag(AzuraCastIncludes.Preferences), static q => q.Include(static a => a.Preferences))
            .IncludeIf(includes.HasFlag(AzuraCastIncludes.Stations), static q => q.Include(static a => a.Stations))
            .IncludeIf(includes.HasFlag(AzuraCastIncludes.Stations) && includes.HasFlag(AzuraCastIncludes.StationChecks), static q => q.Include(static a => a.Stations).ThenInclude(static s => s.Checks))
            .IncludeIf(includes.HasFlag(AzuraCastIncludes.Stations) && includes.HasFlag(AzuraCastIncludes.StationPreferences), static q => q.Include(static a => a.Stations).ThenInclude(static s => s.Preferences))
            .IncludeIf(includes.HasFlag(AzuraCastIncludes.Guild), static q => q.Include(static a => a.Guild))
            .ToListAsync(cancellationToken);
    }

    public async Task<AzuraCastStationEntity?> ReadAzuraCastStationAsync(ulong guildId, int stationId, AzuraCastStationIncludes includes = AzuraCastStationIncludes.None, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.AzuraCastStations
            .AsNoTracking()
            .Where(s => s.AzuraCast.Guild.UniqueId == guildId && s.StationId == stationId)
            .IncludeIf(includes.HasFlag(AzuraCastStationIncludes.Checks), static q => q.Include(static s => s.Checks))
            .IncludeIf(includes.HasFlag(AzuraCastStationIncludes.Preferences), static q => q.Include(static s => s.Preferences))
            .IncludeIf(includes.HasFlag(AzuraCastStationIncludes.Requests), static q => q.Include(static s => s.Requests))
            .IncludeIf(includes.HasFlag(AzuraCastStationIncludes.Instance), static q => q.Include(static s => s.AzuraCast))
            .IncludeIf(includes.HasFlag(AzuraCastStationIncludes.InstancePreferences), static q => q.Include(static s => s.AzuraCast.Preferences))
            .IncludeIf(includes.HasFlag(AzuraCastStationIncludes.InstanceGuild), static q => q.Include(static s => s.AzuraCast.Guild))
            .SingleOrDefaultAsync(cancellationToken);
    }

    public async Task<AzuraCastStationPreferencesEntity?> ReadAzuraCastStationPreferencesAsync(ulong guildId, int stationId, bool loadStation = false, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.AzuraCastStationPreferences
            .AsNoTracking()
            .Where(p => p.Station.AzuraCast.Guild.UniqueId == guildId && p.Station.StationId == stationId)
            .IncludeIf(loadStation, static q => q.Include(static p => p.Station))
            .SingleOrDefaultAsync(cancellationToken);
    }

    public async Task<int> ReadAzuraCastStationRequestsCountAsync(ulong guildId, int stationId, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.AzuraCastStationRequests
            .AsNoTracking()
            .Where(r => r.Station.AzuraCast.Guild.UniqueId == guildId && r.Station.StationId == stationId)
            .CountAsync(cancellationToken);
    }

    public async Task<AzzyBotEntity?> ReadAzzyBotAsync(CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.AzzyBot
            .AsNoTracking()
            .SingleOrDefaultAsync(cancellationToken);
    }

    public async Task<GuildEntity?> ReadGuildAsync(ulong guildId, GuildIncludes includes = GuildIncludes.None, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.Guilds
            .AsNoTracking()
            .Where(g => g.UniqueId == guildId)
            .IncludeIf(includes.HasFlag(GuildIncludes.Preferences), static q => q.Include(static g => g.Preferences))
            .IncludeIf(includes.HasFlag(GuildIncludes.Modules), static q => q.Include(static g => g.AzuraCast).Include(static g => g.AzuraCast!.Checks).Include(static g => g.AzuraCast!.Preferences))
            .IncludeIf(includes.HasFlag(GuildIncludes.Modules), static q => q.Include(static g => g.AzuraCast!.Stations).ThenInclude(static s => s.Checks))
            .IncludeIf(includes.HasFlag(GuildIncludes.Modules), static q => q.Include(static g => g.AzuraCast!.Stations).ThenInclude(static s => s.Preferences))
            .IncludeIf(includes.HasFlag(GuildIncludes.Modules), static q => q.Include(static g => g.MusicStreaming))
            .SingleOrDefaultAsync(cancellationToken);
    }

    public async Task<IReadOnlyList<GuildEntity>> ReadGuildsAsync(GuildIncludes includes = GuildIncludes.None, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.Guilds
            .AsNoTracking()
            .IncludeIf(includes.HasFlag(GuildIncludes.Preferences), static q => q.Include(static g => g.Preferences))
            .IncludeIf(includes.HasFlag(GuildIncludes.Modules), static q => q.Include(static g => g.AzuraCast).Include(static g => g.AzuraCast!.Checks).Include(static g => g.AzuraCast!.Preferences))
            .IncludeIf(includes.HasFlag(GuildIncludes.Modules), static q => q.Include(static g => g.AzuraCast!.Stations).ThenInclude(static s => s.Checks))
            .IncludeIf(includes.HasFlag(GuildIncludes.Modules), static q => q.Include(static g => g.AzuraCast!.Stations).ThenInclude(static s => s.Preferences))
            .IncludeIf(includes.HasFlag(GuildIncludes.Modules), static q => q.Include(static g => g.MusicStreaming))
            .ToListAsync(cancellationToken);
    }

    public async Task<GuildPreferencesEntity?> ReadGuildPreferencesAsync(ulong guildId, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.Guilds
            .AsNoTracking()
            .Where(g => g.UniqueId == guildId)
            .Select(static g => g.Preferences)
            .SingleOrDefaultAsync(cancellationToken);
    }

    public async Task<MusicStreamingEntity?> ReadMusicStreamingAsync(ulong guildId, bool loadGuild = false, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.MusicStreaming
            .AsNoTracking()
            .Where(m => m.Guild.UniqueId == guildId)
            .IncludeIf(loadGuild, static q => q.Include(static m => m.Guild))
            .SingleOrDefaultAsync(cancellationToken);
    }

    public async Task<IReadOnlyList<MusicStreamingEntity>> ReadMusicStreamingAsync(bool loadGuild = false, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.MusicStreaming
            .AsNoTracking()
            .IncludeIf(loadGuild, static q => q.Include(static m => m.Guild))
            .ToListAsync(cancellationToken);
    }

    public async Task<int> UpdateAzuraCastAsync(ulong guildId, Uri? baseUrl = null, string? apiKey = null, bool? isOnline = null, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastEntity? azuraCast = await dbContext.AzuraCast
            .Where(a => a.Guild.UniqueId == guildId)
            .IncludeIf(baseUrl is not null, static q => q.Include(static a => a.Stations))
            .SingleOrDefaultAsync(cancellationToken);

        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guildId);
            return 0;
        }

        int deletedStationKeys = (baseUrl is null) ? 0 : azuraCast.ChangeAddress(baseUrl, apiKey);

        if (!string.IsNullOrEmpty(apiKey))
            azuraCast.AdminApiKey = Crypto.Encrypt(apiKey);

        if (isOnline is not null)
            azuraCast.IsOnline = isOnline.Value;

        dbContext.AzuraCast.Update(azuraCast);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries, cancellationToken);
            deletedStationKeys = await UpdateAzuraCastAsync(guildId, baseUrl, apiKey, isOnline, cancellationToken);

            _logger.DatabaseConcurrencyResolved();
        }

        return deletedStationKeys;
    }

    public Task UpdateAzuraCastChecksAsync(ulong guildId, AzuraCastChecksUpdate update, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(update);

        return UpdateAzuraCastChecksCoreAsync(guildId, update, cancellationToken);
    }

    private async Task UpdateAzuraCastChecksCoreAsync(ulong guildId, AzuraCastChecksUpdate update, CancellationToken cancellationToken)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastChecksEntity? checks = await dbContext.AzuraCastChecks
            .Where(c => c.AzuraCast.Guild.UniqueId == guildId)
            .SingleOrDefaultAsync(cancellationToken);

        if (checks is null)
        {
            _logger.DatabaseAzuraCastChecksNotFound(guildId, 0);
            return;
        }

        if (update.ServerStatus is not null)
            checks.ServerStatus = update.ServerStatus.Value;

        if (update.ServerStatusWhileOffline is not null)
            checks.ServerStatusWhileOffline = update.ServerStatusWhileOffline.Value;

        if (update.ServerStatusOnCommand is not null)
            checks.ServerStatusOnCommand = update.ServerStatusOnCommand.Value;

        if (update.Updates is not null)
            checks.Updates = update.Updates.Value;

        if (update.Changelog is not null)
            checks.UpdatesShowChangelog = update.Changelog.Value;

        if (update.UpdateNotificationCounter is not null)
            checks.UpdateNotificationCounter = update.UpdateNotificationCounter.Value;

        if (update.UpdateLastUpdateCheck)
            checks.LastUpdateCheck = _timeProvider.GetUtcNow();

        if (update.UpdateLastServerStatusCheck)
            checks.LastServerStatusCheck = _timeProvider.GetUtcNow();

        dbContext.AzuraCastChecks.Update(checks);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries, cancellationToken);
            await UpdateAzuraCastChecksAsync(guildId, update, cancellationToken);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public async Task UpdateAzuraCastPreferencesAsync(ulong guildId, ulong? instanceAdminGroup = null, ulong? notificationId = null, ulong? outagesId = null, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastPreferencesEntity? preferences = await dbContext.AzuraCastPreferences
            .Where(p => p.AzuraCast.Guild.UniqueId == guildId)
            .SingleOrDefaultAsync(cancellationToken);

        if (preferences is null)
        {
            _logger.DatabaseAzuraCastPreferencesNotFound(guildId, 0);
            return;
        }

        if (instanceAdminGroup is not null)
            preferences.InstanceAdminRoleId = instanceAdminGroup.Value;

        if (notificationId is not null)
            preferences.NotificationChannelId = notificationId.Value;

        if (outagesId is not null)
            preferences.OutagesChannelId = outagesId.Value;

        dbContext.AzuraCastPreferences.Update(preferences);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries, cancellationToken);
            await UpdateAzuraCastPreferencesAsync(guildId, instanceAdminGroup, notificationId, outagesId, cancellationToken);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    /// <summary>
    /// Records a skip of the song now and returns whether it did. It records nothing while the last skip is younger than <paramref name="pause"/>.
    /// </summary>
    public async Task<bool> TryClaimAzuraCastStationSkipAsync(ulong guildId, int stationId, TimeSpan pause, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        DateTimeOffset now = _timeProvider.GetUtcNow();
        DateTimeOffset latestSkip = now - pause;

        // One statement checks and writes, so only one of several callers gets the skip.
        int claimed = await dbContext.AzuraCastStations
            .Where(s => s.AzuraCast.Guild.UniqueId == guildId && s.StationId == stationId && s.LastSkipTime <= latestSkip)
            .ExecuteUpdateAsync(s => s.SetProperty(static p => p.LastSkipTime, now), cancellationToken);

        return claimed is not 0;
    }

    /// <summary>
    /// Stores the change of a station and its preferences in one save and returns whether it did. It stores nothing for a station that does not exist or a number that is taken.
    /// </summary>
    public Task<bool> UpdateAzuraCastStationAsync(ulong guildId, int currentStationId, AzuraCastStationUpdate update, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(update);

        return UpdateAzuraCastStationCoreAsync(guildId, currentStationId, update, cancellationToken);
    }

    private async Task<bool> UpdateAzuraCastStationCoreAsync(ulong guildId, int currentStationId, AzuraCastStationUpdate update, CancellationToken cancellationToken)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastStationEntity? azuraStation = await dbContext.AzuraCastStations
            .Where(s => s.AzuraCast.Guild.UniqueId == guildId && s.StationId == currentStationId)
            .Include(static s => s.Preferences)
            .SingleOrDefaultAsync(cancellationToken);

        if (azuraStation is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(guildId, 0, currentStationId);
            return false;
        }

        if (update.NewStationId is not null)
        {
            if (await dbContext.AzuraCastStations.AnyAsync(s => s.AzuraCast.Guild.UniqueId == guildId && s.StationId == update.NewStationId, cancellationToken))
                return false;

            azuraStation.StationId = update.NewStationId.Value;
        }

        if (!string.IsNullOrWhiteSpace(update.ApiKey))
            azuraStation.ApiKey = Crypto.Encrypt(update.ApiKey);

        if (update.UpdateLastRequestTime)
            azuraStation.LastRequestTime = _timeProvider.GetUtcNow().AddSeconds(16);

        ApplyPreferences(azuraStation.Preferences, update);

        // Marks only the station. The context sees by itself which preferences changed.
        dbContext.AzuraCastStations.Update(azuraStation);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries, cancellationToken);
            bool isStored = await UpdateAzuraCastStationAsync(guildId, currentStationId, update, cancellationToken);

            _logger.DatabaseConcurrencyResolved();

            return isStored;
        }
        catch (DbUpdateException exception) when (exception.IsUniqueViolation)
        {
            return false;
        }

        return true;
    }

    private static void ApplyPreferences(AzuraCastStationPreferencesEntity preferences, AzuraCastStationUpdate update)
    {
        if (update.StationAdminRoleId is not null)
            preferences.StationAdminRoleId = update.StationAdminRoleId.Value;

        if (update.StationDjRoleId is not null)
            preferences.StationDjRoleId = update.StationDjRoleId.Value;

        if (update.FileUploadChannelId is not null)
            preferences.FileUploadChannelId = update.FileUploadChannelId.Value;

        if (!string.IsNullOrWhiteSpace(update.FileUploadPath))
            preferences.FileUploadPath = update.FileUploadPath;

        if (update.RequestsChannelId is not null)
            preferences.RequestsChannelId = update.RequestsChannelId.Value;

        if (update.ShowPlaylistInNowPlaying is not null)
            preferences.ShowPlaylistInNowPlaying = update.ShowPlaylistInNowPlaying.Value;
    }

    public Task UpdateAzuraCastStationChecksAsync(ulong guildId, int stationId, AzuraCastStationChecksUpdate update, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(update);

        return UpdateAzuraCastStationChecksCoreAsync(guildId, stationId, update, cancellationToken);
    }

    private async Task UpdateAzuraCastStationChecksCoreAsync(ulong guildId, int stationId, AzuraCastStationChecksUpdate update, CancellationToken cancellationToken)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastStationChecksEntity? checks = await dbContext.AzuraCastStationChecks
            .Where(c => c.Station.AzuraCast.Guild.UniqueId == guildId && c.Station.StationId == stationId)
            .SingleOrDefaultAsync(cancellationToken);

        if (checks is null)
        {
            _logger.DatabaseAzuraCastStationChecksNotFound(guildId, 0, stationId);
            return;
        }

        if (update.FileChanges is not null)
            checks.FileChanges = update.FileChanges.Value;

        if (update.UpdateLastFileChangesCheck)
            checks.LastFileChangesCheck = _timeProvider.GetUtcNow();

        dbContext.AzuraCastStationChecks.Update(checks);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries, cancellationToken);
            await UpdateAzuraCastStationChecksAsync(guildId, stationId, update, cancellationToken);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public async Task UpdateAzuraCastStationPreferencesAsync(ulong guildId, int stationId, ulong? nowPlayingEmbedChannelId = null, ulong? nowPlayingEmbedMessageId = null, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastStationPreferencesEntity? preferences = await dbContext.AzuraCastStationPreferences
            .Where(p => p.Station.AzuraCast.Guild.UniqueId == guildId && p.Station.StationId == stationId)
            .SingleOrDefaultAsync(cancellationToken);

        if (preferences is null)
        {
            _logger.DatabaseAzuraCastStationPreferencesNotFound(guildId, 0, stationId);
            return;
        }

        if (nowPlayingEmbedChannelId is not null)
            preferences.NowPlayingEmbedChannelId = nowPlayingEmbedChannelId.Value;

        if (nowPlayingEmbedMessageId is not null)
            preferences.NowPlayingEmbedMessageId = nowPlayingEmbedMessageId.Value;

        dbContext.AzuraCastStationPreferences.Update(preferences);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries, cancellationToken);
            await UpdateAzuraCastStationPreferencesAsync(guildId, stationId, nowPlayingEmbedChannelId, nowPlayingEmbedMessageId, cancellationToken);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public async Task UpdateAzzyBotLastDatabaseCleanupAsync(CancellationToken cancellationToken = default)
        => await UpdateAzzyBotAsync(static (azzyBot, now) => azzyBot.LastDatabaseCleanup = now, cancellationToken);

    public async Task UpdateAzzyBotLastGuildReminderCheckAsync(CancellationToken cancellationToken = default)
        => await UpdateAzzyBotAsync(static (azzyBot, now) => azzyBot.LastGuildReminderCheck = now, cancellationToken);

    public async Task UpdateAzzyBotLastUpdateCheckAsync(CancellationToken cancellationToken = default)
        => await UpdateAzzyBotAsync(static (azzyBot, now) => azzyBot.LastUpdateCheck = now, cancellationToken);

    private async Task UpdateAzzyBotAsync(Action<AzzyBotEntity, DateTimeOffset> setTime, CancellationToken cancellationToken)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzzyBotEntity? azzyBot = await dbContext.AzzyBot.SingleOrDefaultAsync(cancellationToken);
        if (azzyBot is null)
        {
            _logger.DatabaseAzzyBotNotFound();
            return;
        }

        DateTimeOffset now = _timeProvider.GetUtcNow();
        setTime(azzyBot, now);

        dbContext.AzzyBot.Update(azzyBot);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries, cancellationToken);
            await UpdateAzzyBotAsync(setTime, cancellationToken);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public Task UpdateGuildAsync(ulong guildId, GuildUpdate update, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(update);

        return UpdateGuildCoreAsync(guildId, update, cancellationToken);
    }

    private async Task UpdateGuildCoreAsync(ulong guildId, GuildUpdate update, CancellationToken cancellationToken)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        GuildEntity? guild = await dbContext.Guilds
            .Where(g => g.UniqueId == guildId)
            .SingleOrDefaultAsync(cancellationToken);

        if (guild is null)
        {
            _logger.DatabaseGuildNotFound(guildId);
            return;
        }

        DateTimeOffset now = _timeProvider.GetUtcNow();
        if (update.UpdateLastPermissionCheck)
            guild.LastPermissionCheck = now;

        if (update.ReminderLeaveDate is not null)
        {
            guild.ReminderLeaveDate = update.ReminderLeaveDate.Value;
        }
        else if (guild.LegalsAccepted && guild.ConfigSet)
        {
            guild.ReminderLeaveDate = DateTimeOffset.MinValue;
        }

        if (update.LegalsAccepted is not null)
            guild.LegalsAccepted = update.LegalsAccepted.Value;

        dbContext.Guilds.Update(guild);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries, cancellationToken);
            await UpdateGuildAsync(guildId, update, cancellationToken);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public async Task UpdateGuildsLegalsAsync(CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        await dbContext.Guilds.ExecuteUpdateAsync(static g => g.SetProperty(static p => p.LegalsAccepted, valueExpression: false), cancellationToken);
    }

    public async Task UpdateGuildPreferencesAsync(ulong guildId, ulong? adminRoleId = null, ulong? adminNotifyChannelId = null, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        GuildPreferencesEntity? preferences = await dbContext.GuildPreferences
            .Where(p => p.Guild.UniqueId == guildId)
            .Include(static p => p.Guild)
            .SingleOrDefaultAsync(cancellationToken);

        if (preferences is null)
        {
            _logger.DatabaseGuildPreferencesNotFound(guildId);
            return;
        }

        if (adminRoleId is not null)
            preferences.AdminRoleId = adminRoleId.Value;

        if (adminNotifyChannelId is not null)
            preferences.AdminNotifyChannelId = adminNotifyChannelId.Value;

        if (preferences.AdminRoleId is not 0 && preferences.AdminNotifyChannelId is not 0)
            preferences.Guild.ConfigSet = true;

        dbContext.GuildPreferences.Update(preferences);
        dbContext.Guilds.Update(preferences.Guild);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries, cancellationToken);
            await UpdateGuildPreferencesAsync(guildId, adminRoleId, adminNotifyChannelId, cancellationToken);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public async Task UpdateMusicStreamingAsync(ulong guildId, ulong? nowPlayingEmbedChannelId = null, ulong? nowPlayingEmbedMessageId = null, int? volume = null, CancellationToken cancellationToken = default)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        MusicStreamingEntity? musicStreaming = await dbContext.MusicStreaming
            .Where(m => m.Guild.UniqueId == guildId)
            .SingleOrDefaultAsync(cancellationToken);

        if (musicStreaming is null)
        {
            _logger.DatabaseMusicStreamingNotFound(guildId);
            return;
        }

        if (nowPlayingEmbedChannelId is not null)
            musicStreaming.NowPlayingEmbedChannelId = nowPlayingEmbedChannelId.Value;

        if (nowPlayingEmbedMessageId is not null)
            musicStreaming.NowPlayingEmbedMessageId = nowPlayingEmbedMessageId.Value;

        if (volume is not null)
            musicStreaming.Volume = volume.Value;

        dbContext.MusicStreaming.Update(musicStreaming);

        try
        {
            await dbContext.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries, cancellationToken);
            await UpdateMusicStreamingAsync(guildId, nowPlayingEmbedChannelId, nowPlayingEmbedMessageId, volume, cancellationToken);

            _logger.DatabaseConcurrencyResolved();
        }
    }
}
