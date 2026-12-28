using System;
using System.Collections.Generic;
using System.Threading.Tasks;

using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Models.General;

using DSharpPlus.Entities;

namespace AzzyBot.Data.Services.General;

public interface IDbActions
{
    Task CreateAzuraCastAsync(ulong guildId, AzuraCastSetup setup);
    Task<bool> CreateAzuraCastStationAsync(ulong guildId, AzuraCastStationSetup setup);
    Task CreateAzuraCastStationRequestAsync(ulong guildId, int stationId, string songId, bool isInternal = false);
    Task CreateGuildAsync(ulong guildId);
    Task<IEnumerable<DiscordGuild>> CreateGuildsAsync(IReadOnlyDictionary<ulong, DiscordGuild> guilds);
    Task CreateMusicStreamingAsync(ulong guildId, ulong nowPlayingEmbedChannelId = 0, ulong nowPlayingEmbedMessageId = 0, int volume = 50);
    Task DeleteAzuraCastAsync(ulong guildId);
    Task DeleteAzuraCastStationAsync(ulong guildId, int stationId);
    Task DeleteGuildAsync(ulong guildId);
    Task<IEnumerable<ulong>> DeleteGuildsAsync(IAsyncEnumerable<DiscordGuild> guilds);
    Task DeleteMusicStreamingAsync(ulong guildId);
    Task<AzuraCastEntity?> ReadAzuraCastAsync(ulong guildId, AzuraCastIncludes includes = AzuraCastIncludes.None);
    Task<IReadOnlyList<AzuraCastEntity>> ReadAzuraCastsAsync(AzuraCastIncludes includes = AzuraCastIncludes.None);
    Task<AzuraCastStationEntity?> ReadAzuraCastStationAsync(ulong guildId, int stationId, AzuraCastStationIncludes includes = AzuraCastStationIncludes.None);
    Task<AzuraCastStationPreferencesEntity?> ReadAzuraCastStationPreferencesAsync(ulong guildId, int stationId, bool loadStation = false);
    Task<int> ReadAzuraCastStationRequestsCountAsync(ulong guildId, int stationId);
    Task<AzzyBotEntity?> ReadAzzyBotAsync();
    Task<GuildEntity?> ReadGuildAsync(ulong guildId, GuildIncludes includes = GuildIncludes.None);
    Task<IReadOnlyList<GuildEntity>> ReadGuildsAsync(GuildIncludes includes = GuildIncludes.None);
    Task<GuildPreferencesEntity?> ReadGuildPreferencesAsync(ulong guildId);
    Task<MusicStreamingEntity?> ReadMusicStreamingAsync(ulong guildId, bool loadGuild = false);
    Task<IReadOnlyList<MusicStreamingEntity>> ReadMusicStreamingAsync(bool loadGuild = false);
    Task<int> UpdateAzuraCastAsync(ulong guildId, Uri? baseUrl = null, string? apiKey = null, bool? isOnline = null);
    Task UpdateAzuraCastChecksAsync(ulong guildId, AzuraCastChecksUpdate update);
    Task UpdateAzuraCastPreferencesAsync(ulong guildId, ulong? instanceAdminGroup = null, ulong? notificationId = null, ulong? outagesId = null);
    Task<bool> UpdateAzuraCastStationAsync(ulong guildId, int currentStationId, AzuraCastStationUpdate update);
    Task UpdateAzuraCastStationChecksAsync(ulong guildId, int stationId, AzuraCastStationChecksUpdate update);
    Task UpdateAzuraCastStationPreferencesAsync(ulong guildId, int stationId, ulong? stationAdminGroup = null, ulong? stationDjGroup = null, ulong? fileUploadId = null, ulong? nowPlayingEmbedChannelId = null, ulong? nowPlayingEmbedMessageId = null, ulong? requestId = null, string? fileUploadPath = null, bool? playlist = null);
    Task UpdateAzzyBotLastDatabaseCleanupAsync();
    Task UpdateAzzyBotLastGuildReminderCheckAsync();
    Task UpdateAzzyBotLastUpdateCheckAsync();
    Task UpdateGuildAsync(ulong guildId, GuildUpdate update);
    Task UpdateGuildsLegalsAsync();
    Task UpdateGuildPreferencesAsync(ulong guildId, ulong? adminRoleId = null, ulong? adminNotifyChannelId = null);
    Task UpdateMusicStreamingAsync(ulong guildId, ulong? nowPlayingEmbedChannelId = null, ulong? nowPlayingEmbedMessageId = null, int? volume = null);
}
