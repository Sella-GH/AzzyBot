using System;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;

using DSharpPlus.Commands.Processors.SlashCommands;

using Lavalink4NET.Players;
using Lavalink4NET.Rest.Entities.Tracks;
using Lavalink4NET.Tracks;

namespace AzzyBot.Bot.Services.MusicStreaming;

internal interface IMusicStreamingService
{
    LavalinkPlayer? GetLavalinkPlayer(ulong guildId);
    Task<bool> CheckIfPlayedMusicIsStationAsync(SlashCommandContext context, string station, CancellationToken cancellationToken = default);
    Task<bool> ClearQueueAsync(SlashCommandContext context, int position = -1, CancellationToken cancellationToken = default);
    TimeSpan? GetCurrentPosition(ulong guildId);
    Task<TimeSpan?> GetCurrentPositionAsync(SlashCommandContext context, CancellationToken cancellationToken = default);
    Task<IEnumerable<ITrackQueueItem>?> HistoryAsync(SlashCommandContext context, bool queue = false, CancellationToken cancellationToken = default);
    Task<bool> JoinChannelAsync(SlashCommandContext context, CancellationToken cancellationToken = default);
    LavalinkTrack? NowPlaying(ulong guildId);
    Task<LavalinkTrack?> NowPlayingAsync(SlashCommandContext context, CancellationToken cancellationToken = default);
    Task<bool> PauseAsync(SlashCommandContext context, CancellationToken cancellationToken = default);
    Task<string?> PlayMusicAsync(SlashCommandContext context, string query, TrackSearchMode searchMode, float volume, CancellationToken cancellationToken = default);
    Task<bool> PlayMountMusicAsync(SlashCommandContext context, string mountPoint, float volume, CancellationToken cancellationToken = default);
    Task<bool> ResumeAsync(SlashCommandContext context, CancellationToken cancellationToken = default);
    Task<bool> SetVolumeAsync(SlashCommandContext context, float volume, CancellationToken cancellationToken = default);
    Task<bool> SkipSongAsync(SlashCommandContext context, int count = 1, CancellationToken cancellationToken = default);
    Task<bool> StopMusicAsync(SlashCommandContext context, bool disconnect = false, CancellationToken cancellationToken = default);
}
