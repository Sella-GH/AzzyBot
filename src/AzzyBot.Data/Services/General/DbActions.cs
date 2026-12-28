using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Linq;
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

    private async Task HandleConcurrencyExceptionAsync(IReadOnlyList<EntityEntry> entries)
    {
        _logger.DatabaseConcurrencyHandlerEnter();

        foreach (EntityEntry entry in entries)
        {
            _logger.DatabaseConcurrencyEntry(entry.Entity.GetType().Name);

            PropertyValues proposedValues = entry.CurrentValues;
            PropertyValues? databaseValues = await entry.GetDatabaseValuesAsync();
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

    public Task CreateAzuraCastAsync(ulong guildId, AzuraCastSetup setup)
    {
        ArgumentNullException.ThrowIfNull(setup);
        ArgumentNullException.ThrowIfNull(setup.BaseUrl, nameof(setup));

        return CreateAzuraCastCoreAsync(guildId, setup);
    }

    private async Task CreateAzuraCastCoreAsync(ulong guildId, AzuraCastSetup setup)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        GuildEntity? guild = await dbContext.Guilds.SingleOrDefaultAsync(g => g.UniqueId == guildId);
        if (guild is null)
        {
            _logger.DatabaseGuildNotFound(guildId);
            return;
        }

        if (await dbContext.AzuraCast.AnyAsync(a => a.Guild.UniqueId == guildId))
            return;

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

        await dbContext.AzuraCast.AddAsync(azuraCast);
        await dbContext.SaveChangesAsync();
    }

    public Task CreateAzuraCastStationAsync(ulong guildId, AzuraCastStationSetup setup)
    {
        ArgumentNullException.ThrowIfNull(setup);

        return CreateAzuraCastStationCoreAsync(guildId, setup);
    }

    private async Task CreateAzuraCastStationCoreAsync(ulong guildId, AzuraCastStationSetup setup)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastEntity? azuraCast = await dbContext.AzuraCast.SingleOrDefaultAsync(a => a.Guild.UniqueId == guildId);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guildId);
            return;
        }

        if (await dbContext.AzuraCastStations.AnyAsync(s => s.AzuraCast.Guild.UniqueId == guildId && s.StationId == setup.StationId))
            return;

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

        await dbContext.AzuraCastStations.AddAsync(station);
        await dbContext.SaveChangesAsync();
    }

    public Task CreateAzuraCastStationRequestAsync(ulong guildId, int stationId, string songId, bool isInternal = false)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(songId);

        return CreateAzuraCastStationRequestCoreAsync(guildId, stationId, songId, isInternal);
    }

    private async Task CreateAzuraCastStationRequestCoreAsync(ulong guildId, int stationId, string songId, bool isInternal)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastStationEntity? station = await dbContext.AzuraCastStations.SingleOrDefaultAsync(s => s.AzuraCast.Guild.UniqueId == guildId && s.StationId == stationId);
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

        await dbContext.AzuraCastStationRequests.AddAsync(request);
        await dbContext.SaveChangesAsync();
    }

    public async Task CreateGuildAsync(ulong guildId)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        if (await dbContext.Guilds.AnyAsync(g => g.UniqueId == guildId))
            return;

        GuildEntity guild = new() { UniqueId = guildId };
        await dbContext.Guilds.AddAsync(guild);
        await dbContext.SaveChangesAsync();
    }

    /// <summary>
    /// Checks and adds <see cref="DiscordGuild"/> to the database in which the bot is a member of.
    /// </summary>
    /// <param name="guilds">The list of <see cref="DiscordGuild"/> in which the bot is a member of.</param>
    /// <returns>An <see cref="IEnumerable{T}"/>with the added <see cref="DiscordGuild"/>s.</returns>
    public Task<IEnumerable<DiscordGuild>> CreateGuildsAsync(IReadOnlyDictionary<ulong, DiscordGuild> guilds)
    {
        ArgumentNullException.ThrowIfNull(guilds);

        return CreateGuildsCoreAsync(guilds);
    }

    private async Task<IEnumerable<DiscordGuild>> CreateGuildsCoreAsync(IReadOnlyDictionary<ulong, DiscordGuild> guilds)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        IEnumerable<GuildEntity> existingGuilds = dbContext.Guilds;
        IEnumerable<GuildEntity> newGuilds = [.. guilds.Keys
            .Where(guild => !existingGuilds.Select(static g => g.UniqueId).Contains(guild))
            .Select(static guild => new GuildEntity() { UniqueId = guild })];

        if (!newGuilds.Any())
            return [];

        await dbContext.Guilds.AddRangeAsync(newGuilds);
        await dbContext.SaveChangesAsync();

        return newGuilds
            .Where(guild => guilds.ContainsKey(guild.UniqueId))
            .Select(guild => guilds[guild.UniqueId]);
    }

    public async Task CreateMusicStreamingAsync(ulong guildId, ulong nowPlayingEmbedChannelId = 0, ulong nowPlayingEmbedMessageId = 0, int volume = 50)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        GuildEntity? guild = await dbContext.Guilds.SingleOrDefaultAsync(g => g.UniqueId == guildId);
        if (guild is null)
        {
            _logger.DatabaseGuildNotFound(guildId);
            return;
        }

        if (await dbContext.MusicStreaming.AnyAsync(m => m.Guild.UniqueId == guildId))
            return;

        MusicStreamingEntity musicStreaming = new()
        {
            NowPlayingEmbedChannelId = nowPlayingEmbedChannelId,
            NowPlayingEmbedMessageId = nowPlayingEmbedMessageId,
            Volume = volume,
            GuildId = guild.Id
        };

        await dbContext.MusicStreaming.AddAsync(musicStreaming);
        await dbContext.SaveChangesAsync();
    }

    public async Task DeleteAzuraCastAsync(ulong guildId)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        try
        {
            await dbContext.AzuraCast.Where(a => a.Guild.UniqueId == guildId).ExecuteDeleteAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);

            await DeleteAzuraCastAsync(guildId);
        }
    }

    public async Task DeleteAzuraCastStationAsync(int stationId)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        try
        {
            await dbContext.AzuraCastStations.Where(s => s.StationId == stationId).ExecuteDeleteAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);

            await DeleteAzuraCastStationAsync(stationId);
        }
    }

    public async Task DeleteGuildAsync(ulong guildId)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        try
        {
            await dbContext.MusicStreaming.Where(m => m.Guild.UniqueId == guildId).ExecuteDeleteAsync();
            await dbContext.AzuraCast.Where(a => a.Guild.UniqueId == guildId).ExecuteDeleteAsync();
            await dbContext.Guilds.Where(g => g.UniqueId == guildId).ExecuteDeleteAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);

            await DeleteGuildAsync(guildId);
        }
    }

    /// <summary>
    /// Checks and deletes <see cref="DiscordGuild"/>s from the database in which the bot is no longer a member of.
    /// </summary>
    /// <param name="guilds">The list of <see cref="DiscordGuild"/>s in which the bot is a member of.</param>
    /// <returns>An <see cref="IEnumerable{T}"/>with the deleted <see cref="DiscordGuild"/> ids as a <see langword="ulong"/>.</returns>
    public Task<IEnumerable<ulong>> DeleteGuildsAsync(IAsyncEnumerable<DiscordGuild> guilds)
    {
        ArgumentNullException.ThrowIfNull(guilds);

        return DeleteGuildsCoreAsync(guilds);
    }

    [SuppressMessage("Usage", "MA0080:Use a cancellation token using .WithCancellation()", Justification = "The interface method takes no token that could be passed on (2026-12-28).")]
    private async Task<IEnumerable<ulong>> DeleteGuildsCoreAsync(IAsyncEnumerable<DiscordGuild> guilds)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        HashSet<ulong> currentGuildIds = [];
        await foreach (DiscordGuild guild in guilds)
        {
            currentGuildIds.Add(guild.Id);
        }

        IEnumerable<GuildEntity> existingGuilds = dbContext.Guilds;
        IEnumerable<GuildEntity> guildsToDelete = [.. existingGuilds.Where(guild => !currentGuildIds.Contains(guild.UniqueId))];

        if (!guildsToDelete.Any())
            return [];

        try
        {
            await dbContext.AzuraCast.Where(a => guildsToDelete.Select(static g => g.UniqueId).Contains(a.Guild.UniqueId)).ExecuteDeleteAsync();
            await dbContext.Guilds.Where(g => guildsToDelete.Select(static g => g.UniqueId).Contains(g.UniqueId)).ExecuteDeleteAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);

            return await DeleteGuildsAsync(guilds);
        }

        return guildsToDelete
            .Where(guild => !currentGuildIds.Contains(guild.UniqueId))
            .Select(static guild => guild.UniqueId);
    }

    public async Task DeleteMusicStreamingAsync(ulong guildId)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        try
        {
            await dbContext.MusicStreaming.Where(m => m.Guild.UniqueId == guildId).ExecuteDeleteAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);

            await DeleteMusicStreamingAsync(guildId);
        }
    }

    public async Task<AzuraCastEntity?> ReadAzuraCastAsync(ulong guildId, AzuraCastIncludes includes = AzuraCastIncludes.None)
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
            .SingleOrDefaultAsync();
    }

    public async Task<IReadOnlyList<AzuraCastEntity>> ReadAzuraCastsAsync(AzuraCastIncludes includes = AzuraCastIncludes.None)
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
            .ToListAsync();
    }

    public async Task<AzuraCastStationEntity?> ReadAzuraCastStationAsync(ulong guildId, int stationId, AzuraCastStationIncludes includes = AzuraCastStationIncludes.None)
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
            .SingleOrDefaultAsync();
    }

    public async Task<AzuraCastStationPreferencesEntity?> ReadAzuraCastStationPreferencesAsync(ulong guildId, int stationId, bool loadStation = false)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.AzuraCastStationPreferences
            .AsNoTracking()
            .Where(p => p.Station.AzuraCast.Guild.UniqueId == guildId && p.Station.StationId == stationId)
            .IncludeIf(loadStation, static q => q.Include(static p => p.Station))
            .SingleOrDefaultAsync();
    }

    public async Task<int> ReadAzuraCastStationRequestsCountAsync(ulong guildId, int stationId)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.AzuraCastStationRequests
            .AsNoTracking()
            .Where(r => r.Station.AzuraCast.Guild.UniqueId == guildId && r.Station.StationId == stationId)
            .CountAsync();
    }

    public async Task<AzzyBotEntity?> ReadAzzyBotAsync()
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.AzzyBot
            .AsNoTracking()
            .SingleOrDefaultAsync();
    }

    public async Task<GuildEntity?> ReadGuildAsync(ulong guildId, GuildIncludes includes = GuildIncludes.None)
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
            .SingleOrDefaultAsync();
    }

    public async Task<IReadOnlyList<GuildEntity>> ReadGuildsAsync(GuildIncludes includes = GuildIncludes.None)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.Guilds
            .AsNoTracking()
            .IncludeIf(includes.HasFlag(GuildIncludes.Preferences), static q => q.Include(static g => g.Preferences))
            .IncludeIf(includes.HasFlag(GuildIncludes.Modules), static q => q.Include(static g => g.AzuraCast).Include(static g => g.AzuraCast!.Checks).Include(static g => g.AzuraCast!.Preferences))
            .IncludeIf(includes.HasFlag(GuildIncludes.Modules), static q => q.Include(static g => g.AzuraCast!.Stations).ThenInclude(static s => s.Checks))
            .IncludeIf(includes.HasFlag(GuildIncludes.Modules), static q => q.Include(static g => g.AzuraCast!.Stations).ThenInclude(static s => s.Preferences))
            .IncludeIf(includes.HasFlag(GuildIncludes.Modules), static q => q.Include(static g => g.MusicStreaming))
            .ToListAsync();
    }

    public async Task<GuildPreferencesEntity?> ReadGuildPreferencesAsync(ulong guildId)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.Guilds
            .AsNoTracking()
            .Where(g => g.UniqueId == guildId)
            .Select(static g => g.Preferences)
            .SingleOrDefaultAsync();
    }

    public async Task<MusicStreamingEntity?> ReadMusicStreamingAsync(ulong guildId, bool loadGuild = false)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.MusicStreaming
            .AsNoTracking()
            .Where(m => m.Guild.UniqueId == guildId)
            .IncludeIf(loadGuild, static q => q.Include(static m => m.Guild))
            .SingleOrDefaultAsync();
    }

    public async Task<IReadOnlyList<MusicStreamingEntity>> ReadMusicStreamingAsync(bool loadGuild = false)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        return await dbContext.MusicStreaming
            .AsNoTracking()
            .IncludeIf(loadGuild, static q => q.Include(static m => m.Guild))
            .ToListAsync();
    }

    public async Task<int> UpdateAzuraCastAsync(ulong guildId, Uri? baseUrl = null, string? apiKey = null, bool? isOnline = null)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastEntity? azuraCast = await dbContext.AzuraCast
            .Where(a => a.Guild.UniqueId == guildId)
            .IncludeIf(baseUrl is not null, static q => q.Include(static a => a.Stations))
            .SingleOrDefaultAsync();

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
            await dbContext.SaveChangesAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);
            deletedStationKeys = await UpdateAzuraCastAsync(guildId, baseUrl, apiKey, isOnline);

            _logger.DatabaseConcurrencyResolved();
        }

        return deletedStationKeys;
    }

    public Task UpdateAzuraCastChecksAsync(ulong guildId, AzuraCastChecksUpdate update)
    {
        ArgumentNullException.ThrowIfNull(update);

        return UpdateAzuraCastChecksCoreAsync(guildId, update);
    }

    private async Task UpdateAzuraCastChecksCoreAsync(ulong guildId, AzuraCastChecksUpdate update)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastChecksEntity? checks = await dbContext.AzuraCastChecks
            .Where(c => c.AzuraCast.Guild.UniqueId == guildId)
            .SingleOrDefaultAsync();

        if (checks is null)
        {
            _logger.DatabaseAzuraCastChecksNotFound(guildId, 0);
            return;
        }

        if (update.ServerStatus is not null)
            checks.ServerStatus = update.ServerStatus.Value;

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
            await dbContext.SaveChangesAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);
            await UpdateAzuraCastChecksAsync(guildId, update);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public async Task UpdateAzuraCastPreferencesAsync(ulong guildId, ulong? instanceAdminGroup = null, ulong? notificationId = null, ulong? outagesId = null)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastPreferencesEntity? preferences = await dbContext.AzuraCastPreferences
            .Where(p => p.AzuraCast.Guild.UniqueId == guildId)
            .SingleOrDefaultAsync();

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
            await dbContext.SaveChangesAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);
            await UpdateAzuraCastPreferencesAsync(guildId, instanceAdminGroup, notificationId, outagesId);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public Task UpdateAzuraCastStationAsync(ulong guildId, int currentStationId, AzuraCastStationUpdate update)
    {
        ArgumentNullException.ThrowIfNull(update);

        return UpdateAzuraCastStationCoreAsync(guildId, currentStationId, update);
    }

    private async Task UpdateAzuraCastStationCoreAsync(ulong guildId, int currentStationId, AzuraCastStationUpdate update)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastStationEntity? azuraStation = await dbContext.AzuraCastStations
            .Where(s => s.AzuraCast.Guild.UniqueId == guildId && s.StationId == currentStationId)
            .SingleOrDefaultAsync();

        if (azuraStation is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(guildId, 0, currentStationId);
            return;
        }

        if (update.NewStationId is not null)
            azuraStation.StationId = update.NewStationId.Value;

        if (!string.IsNullOrEmpty(update.ApiKey))
            azuraStation.ApiKey = Crypto.Encrypt(update.ApiKey);

        if (update.UpdateLastSkipTime)
            azuraStation.LastSkipTime = _timeProvider.GetUtcNow();

        if (update.UpdateLastRequestTime)
            azuraStation.LastRequestTime = _timeProvider.GetUtcNow().AddSeconds(16);

        dbContext.AzuraCastStations.Update(azuraStation);

        try
        {
            await dbContext.SaveChangesAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);
            await UpdateAzuraCastStationAsync(guildId, currentStationId, update);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public Task UpdateAzuraCastStationChecksAsync(ulong guildId, int stationId, AzuraCastStationChecksUpdate update)
    {
        ArgumentNullException.ThrowIfNull(update);

        return UpdateAzuraCastStationChecksCoreAsync(guildId, stationId, update);
    }

    private async Task UpdateAzuraCastStationChecksCoreAsync(ulong guildId, int stationId, AzuraCastStationChecksUpdate update)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastStationChecksEntity? checks = await dbContext.AzuraCastStationChecks
            .Where(c => c.Station.AzuraCast.Guild.UniqueId == guildId && c.Station.StationId == stationId)
            .SingleOrDefaultAsync();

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
            await dbContext.SaveChangesAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);
            await UpdateAzuraCastStationChecksAsync(guildId, stationId, update);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public async Task UpdateAzuraCastStationPreferencesAsync(ulong guildId, int stationId, ulong? stationAdminGroup = null, ulong? stationDjGroup = null, ulong? fileUploadId = null, ulong? nowPlayingEmbedChannelId = null, ulong? nowPlayingEmbedMessageId = null, ulong? requestId = null, string? fileUploadPath = null, bool? playlist = null)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzuraCastStationPreferencesEntity? preferences = await dbContext.AzuraCastStationPreferences
            .Where(p => p.Station.AzuraCast.Guild.UniqueId == guildId && p.Station.StationId == stationId)
            .SingleOrDefaultAsync();

        if (preferences is null)
        {
            _logger.DatabaseAzuraCastStationPreferencesNotFound(guildId, 0, stationId);
            return;
        }

        if (stationAdminGroup is not null)
            preferences.StationAdminRoleId = stationAdminGroup.Value;

        if (stationDjGroup is not null)
            preferences.StationDjRoleId = stationDjGroup.Value;

        if (fileUploadId is not null)
            preferences.FileUploadChannelId = fileUploadId.Value;

        if (nowPlayingEmbedChannelId is not null)
            preferences.NowPlayingEmbedChannelId = nowPlayingEmbedChannelId.Value;

        if (nowPlayingEmbedMessageId is not null)
            preferences.NowPlayingEmbedMessageId = nowPlayingEmbedMessageId.Value;

        if (requestId is not null)
            preferences.RequestsChannelId = requestId.Value;

        if (!string.IsNullOrEmpty(fileUploadPath))
            preferences.FileUploadPath = fileUploadPath;

        if (playlist is not null)
            preferences.ShowPlaylistInNowPlaying = playlist.Value;

        dbContext.AzuraCastStationPreferences.Update(preferences);

        try
        {
            await dbContext.SaveChangesAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);
            await UpdateAzuraCastStationPreferencesAsync(guildId, stationId, stationAdminGroup, stationDjGroup, fileUploadId, nowPlayingEmbedChannelId, nowPlayingEmbedMessageId, requestId, fileUploadPath, playlist);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public async Task UpdateAzzyBotLastDatabaseCleanupAsync()
        => await UpdateAzzyBotAsync(static (azzyBot, now) => azzyBot.LastDatabaseCleanup = now);

    public async Task UpdateAzzyBotLastGuildReminderCheckAsync()
        => await UpdateAzzyBotAsync(static (azzyBot, now) => azzyBot.LastGuildReminderCheck = now);

    public async Task UpdateAzzyBotLastUpdateCheckAsync()
        => await UpdateAzzyBotAsync(static (azzyBot, now) => azzyBot.LastUpdateCheck = now);

    private async Task UpdateAzzyBotAsync(Action<AzzyBotEntity, DateTimeOffset> setTime)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        AzzyBotEntity? azzyBot = await dbContext.AzzyBot.SingleOrDefaultAsync();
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
            await dbContext.SaveChangesAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);
            await UpdateAzzyBotAsync(setTime);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public Task UpdateGuildAsync(ulong guildId, GuildUpdate update)
    {
        ArgumentNullException.ThrowIfNull(update);

        return UpdateGuildCoreAsync(guildId, update);
    }

    private async Task UpdateGuildCoreAsync(ulong guildId, GuildUpdate update)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        GuildEntity? guild = await dbContext.Guilds
            .Where(g => g.UniqueId == guildId)
            .SingleOrDefaultAsync();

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
            await dbContext.SaveChangesAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);
            await UpdateGuildAsync(guildId, update);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public async Task UpdateGuildsLegalsAsync()
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        try
        {
            await dbContext.Guilds.ExecuteUpdateAsync(static g => g.SetProperty(static p => p.LegalsAccepted, valueExpression: false));
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);
            await UpdateGuildsLegalsAsync();

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public async Task UpdateGuildPreferencesAsync(ulong guildId, ulong? adminRoleId = null, ulong? adminNotifyChannelId = null)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        GuildPreferencesEntity? preferences = await dbContext.GuildPreferences
            .Where(p => p.Guild.UniqueId == guildId)
            .Include(static p => p.Guild)
            .SingleOrDefaultAsync();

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
            await dbContext.SaveChangesAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);
            await UpdateGuildPreferencesAsync(guildId, adminRoleId, adminNotifyChannelId);

            _logger.DatabaseConcurrencyResolved();
        }
    }

    public async Task UpdateMusicStreamingAsync(ulong guildId, ulong? nowPlayingEmbedChannelId = null, ulong? nowPlayingEmbedMessageId = null, int? volume = null)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        MusicStreamingEntity? musicStreaming = await dbContext.MusicStreaming
            .Where(m => m.Guild.UniqueId == guildId)
            .SingleOrDefaultAsync();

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
            await dbContext.SaveChangesAsync();
        }
        catch (DbUpdateConcurrencyException exception)
        {
            _logger.DatabaseConcurrencyException(exception);

            await HandleConcurrencyExceptionAsync(exception.Entries);
            await UpdateMusicStreamingAsync(guildId, nowPlayingEmbedChannelId, nowPlayingEmbedMessageId, volume);

            _logger.DatabaseConcurrencyResolved();
        }
    }
}
