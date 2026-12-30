using System;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Models.General;

using DSharpPlus.Entities;

namespace AzzyBot.Data.Services.General;

public interface IDbActions
{
    Task<bool> CreateAzuraCastAsync(ulong guildId, AzuraCastSetup setup, CancellationToken cancellationToken = default);
    Task<bool> CreateAzuraCastStationAsync(ulong guildId, AzuraCastStationSetup setup, CancellationToken cancellationToken = default);
    Task CreateAzuraCastStationRequestAsync(ulong guildId, int stationId, string songId, bool isInternal = false, CancellationToken cancellationToken = default);
    Task CreateGuildAsync(ulong guildId, CancellationToken cancellationToken = default);
    Task<IEnumerable<DiscordGuild>> CreateGuildsAsync(IReadOnlyDictionary<ulong, DiscordGuild> guilds, CancellationToken cancellationToken = default);
    Task<bool> CreateMusicStreamingAsync(ulong guildId, ulong nowPlayingEmbedChannelId = 0, ulong nowPlayingEmbedMessageId = 0, int volume = 50, CancellationToken cancellationToken = default);
    Task DeleteAzuraCastAsync(ulong guildId, CancellationToken cancellationToken = default);
    Task DeleteAzuraCastStationAsync(ulong guildId, int stationId, CancellationToken cancellationToken = default);
    Task DeleteGuildAsync(ulong guildId, CancellationToken cancellationToken = default);
    Task<IEnumerable<ulong>> DeleteGuildsAsync(IAsyncEnumerable<DiscordGuild> guilds, CancellationToken cancellationToken = default);
    Task DeleteMusicStreamingAsync(ulong guildId, CancellationToken cancellationToken = default);
    Task<AzuraCastEntity?> ReadAzuraCastAsync(ulong guildId, AzuraCastIncludes includes = AzuraCastIncludes.None, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<AzuraCastEntity>> ReadAzuraCastsAsync(AzuraCastIncludes includes = AzuraCastIncludes.None, CancellationToken cancellationToken = default);
    Task<AzuraCastStationEntity?> ReadAzuraCastStationAsync(ulong guildId, int stationId, AzuraCastStationIncludes includes = AzuraCastStationIncludes.None, CancellationToken cancellationToken = default);
    Task<AzuraCastStationPreferencesEntity?> ReadAzuraCastStationPreferencesAsync(ulong guildId, int stationId, bool loadStation = false, CancellationToken cancellationToken = default);
    Task<int> ReadAzuraCastStationRequestsCountAsync(ulong guildId, int stationId, CancellationToken cancellationToken = default);
    Task<AzzyBotEntity?> ReadAzzyBotAsync(CancellationToken cancellationToken = default);
    Task<GuildEntity?> ReadGuildAsync(ulong guildId, GuildIncludes includes = GuildIncludes.None, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<GuildEntity>> ReadGuildsAsync(GuildIncludes includes = GuildIncludes.None, CancellationToken cancellationToken = default);
    Task<GuildPreferencesEntity?> ReadGuildPreferencesAsync(ulong guildId, CancellationToken cancellationToken = default);
    Task<MusicStreamingEntity?> ReadMusicStreamingAsync(ulong guildId, bool loadGuild = false, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<MusicStreamingEntity>> ReadMusicStreamingAsync(bool loadGuild = false, CancellationToken cancellationToken = default);
    Task<bool> TryClaimAzuraCastStationSkipAsync(ulong guildId, int stationId, TimeSpan pause, CancellationToken cancellationToken = default);
    Task<int> UpdateAzuraCastAsync(ulong guildId, Uri? baseUrl = null, string? apiKey = null, bool? isOnline = null, CancellationToken cancellationToken = default);
    Task UpdateAzuraCastChecksAsync(ulong guildId, AzuraCastChecksUpdate update, CancellationToken cancellationToken = default);
    Task UpdateAzuraCastPreferencesAsync(ulong guildId, ulong? instanceAdminGroup = null, ulong? notificationId = null, ulong? outagesId = null, CancellationToken cancellationToken = default);
    Task<bool> UpdateAzuraCastStationAsync(ulong guildId, int currentStationId, AzuraCastStationUpdate update, CancellationToken cancellationToken = default);
    Task UpdateAzuraCastStationChecksAsync(ulong guildId, int stationId, AzuraCastStationChecksUpdate update, CancellationToken cancellationToken = default);
    Task UpdateAzuraCastStationPreferencesAsync(ulong guildId, int stationId, ulong? nowPlayingEmbedChannelId = null, ulong? nowPlayingEmbedMessageId = null, CancellationToken cancellationToken = default);
    Task UpdateAzzyBotLastDatabaseCleanupAsync(CancellationToken cancellationToken = default);
    Task UpdateAzzyBotLastGuildReminderCheckAsync(CancellationToken cancellationToken = default);
    Task UpdateAzzyBotLastUpdateCheckAsync(CancellationToken cancellationToken = default);
    Task UpdateGuildAsync(ulong guildId, GuildUpdate update, CancellationToken cancellationToken = default);
    Task UpdateGuildsLegalsAsync(CancellationToken cancellationToken = default);
    Task UpdateGuildPreferencesAsync(ulong guildId, ulong? adminRoleId = null, ulong? adminNotifyChannelId = null, CancellationToken cancellationToken = default);
    Task UpdateMusicStreamingAsync(ulong guildId, ulong? nowPlayingEmbedChannelId = null, ulong? nowPlayingEmbedMessageId = null, int? volume = null, CancellationToken cancellationToken = default);
}
