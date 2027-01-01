using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Net.Sockets;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Core.Utilities.General;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;

using Lavalink4NET;
using Lavalink4NET.Clients;
using Lavalink4NET.Players;
using Lavalink4NET.Players.Preconditions;
using Lavalink4NET.Players.Queued;
using Lavalink4NET.Rest.Entities;
using Lavalink4NET.Rest.Entities.Tracks;
using Lavalink4NET.Tracks;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Services.MusicStreaming;

internal sealed class MusicStreamingService(IAudioService audioService, ILogger<MusicStreamingService> logger, IDiscordBotService botService, IPrivateHostGuard privateHostGuard) : IMusicStreamingService
{
    private readonly IAudioService _audioService = audioService;
    private readonly ILogger<MusicStreamingService> _logger = logger;
    private readonly IDiscordBotService _botService = botService;
    private readonly IPrivateHostGuard _privateHostGuard = privateHostGuard;

    public LavalinkPlayer? GetLavalinkPlayer(ulong guildId)
    {
        ArgumentOutOfRangeException.ThrowIfZero(guildId);

        return (_audioService.Players.TryGetPlayer(guildId, out LavalinkPlayer? player)) ? player : null;
    }

    private Task<LavalinkPlayer?> GetLavalinkPlayerAsync(SlashCommandContext context, bool useDefault = true, bool connectToVoice = false, bool suppressResponse = false, bool ignoreVoice = false, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));
        ArgumentNullException.ThrowIfNull(context.Member, nameof(context));

        return GetLavalinkPlayerCoreAsync(context, context.Guild, context.Member, useDefault, connectToVoice, suppressResponse, ignoreVoice, cancellationToken);
    }

    private async Task<LavalinkPlayer?> GetLavalinkPlayerCoreAsync(SlashCommandContext context, DiscordGuild guild, DiscordMember member, bool useDefault, bool connectToVoice, bool suppressResponse, bool ignoreVoice, CancellationToken cancellationToken)
    {
        if (member.VoiceState is null)
        {
            _logger.UserNotConnected(context.User.Username);

            if (!suppressResponse)
                await context.EditResponseAsync(GeneralTextConstants.VoiceNotConnected);

            if (!ignoreVoice)
                return null;
        }

        ulong? channelId = member.VoiceState?.ChannelId;
        if (channelId is null)
            _logger.UserNotConnectedSetChannelId();

        bool canConnect = true;
        if (channelId is null)
        {
            if (!suppressResponse)
                await context.EditResponseAsync(GeneralTextConstants.VoiceNoUser);

            return null;
        }

        if (channelId is not 0)
        {
            DiscordMember? bot = await _botService.GetDiscordMemberAsync(guild.Id);
            if (bot is null)
            {
                _logger.DiscordItemNotFound(nameof(DiscordMember), guild.Id);
                canConnect = false;
            }
            else if (!await _botService.CheckChannelPermissionsAsync(bot, channelId.Value, [DiscordPermission.Connect, DiscordPermission.Speak, DiscordPermission.ViewChannel]))
            {
                canConnect = false;
            }
        }

        if (!canConnect)
        {
            if (!suppressResponse)
                await context.EditResponseAsync("I don't have permission to connect to the voice channel.");

            return null;
        }

        PlayerResult<LavalinkPlayer> defaultPlayer;
        PlayerResult<QueuedLavalinkPlayer> queuedPlayer;
        PlayerChannelBehavior channelBehaviour = (connectToVoice)
            ? PlayerChannelBehavior.Join
            : PlayerChannelBehavior.None;

        MemberVoiceStateBehavior voiceStateBehaviour = (ignoreVoice)
            ? MemberVoiceStateBehavior.Ignore
            : MemberVoiceStateBehavior.RequireSame;

        PlayerRetrieveOptions retrieveOptions = new(channelBehaviour, voiceStateBehaviour);

        string errorMessage;
        if (useDefault)
        {
            LavalinkPlayerOptions defaultPlayerOptions = new()
            {
                DisconnectOnDestroy = true,
                SelfDeaf = true
            };

            defaultPlayer = await GetLavalinkDefaultPlayerAsync(guild.Id, channelId.Value, defaultPlayerOptions, in retrieveOptions, cancellationToken);
            if (defaultPlayer.IsSuccess)
                return defaultPlayer.Player;

            errorMessage = PostPlayerRetrieveError(defaultPlayer.Status, defaultPlayer.Precondition?.ToString());
        }
        else
        {
            QueuedLavalinkPlayerOptions queuedPlayerOptions = new()
            {
                ClearHistoryOnStop = false,
                ClearQueueOnStop = false,
                DefaultTrackRepeatMode = TrackRepeatMode.None,
                DisconnectOnDestroy = true,
                EnableAutoPlay = true,
                HistoryBehavior = TrackHistoryBehavior.Full,
                HistoryCapacity = int.MaxValue,
                ResetTrackRepeatOnStop = true,
                RespectTrackRepeatOnSkip = false,
                SelfDeaf = true
            };

            queuedPlayer = await GetLavalinkQueuedPlayerAsync(guild.Id, channelId.Value, queuedPlayerOptions, in retrieveOptions, cancellationToken);
            if (queuedPlayer.IsSuccess)
                return queuedPlayer.Player;

            errorMessage = PostPlayerRetrieveError(queuedPlayer.Status, queuedPlayer.Precondition?.ToString());
        }

        if (!suppressResponse)
            await context.EditResponseAsync(errorMessage);

        return null;
    }

    private ValueTask<PlayerResult<LavalinkPlayer>> GetLavalinkDefaultPlayerAsync(ulong guildId, ulong channelId, LavalinkPlayerOptions playerOptions, in PlayerRetrieveOptions retrieveOptions, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(playerOptions);

        return GetLavalinkDefaultPlayerCoreAsync(guildId, channelId, playerOptions, retrieveOptions, cancellationToken);
    }

    private async ValueTask<PlayerResult<LavalinkPlayer>> GetLavalinkDefaultPlayerCoreAsync(ulong guildId, ulong channelId, LavalinkPlayerOptions playerOptions, PlayerRetrieveOptions retrieveOptions, CancellationToken cancellationToken)
        => await _audioService.Players.RetrieveAsync(guildId, channelId, PlayerFactory.Default, Options.Create(playerOptions), retrieveOptions, cancellationToken);

    private ValueTask<PlayerResult<QueuedLavalinkPlayer>> GetLavalinkQueuedPlayerAsync(ulong guildId, ulong channelId, QueuedLavalinkPlayerOptions playerOptions, in PlayerRetrieveOptions retrieveOptions, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(playerOptions);

        return GetLavalinkQueuedPlayerCoreAsync(guildId, channelId, playerOptions, retrieveOptions, cancellationToken);
    }

    private async ValueTask<PlayerResult<QueuedLavalinkPlayer>> GetLavalinkQueuedPlayerCoreAsync(ulong guildId, ulong channelId, QueuedLavalinkPlayerOptions playerOptions, PlayerRetrieveOptions retrieveOptions, CancellationToken cancellationToken)
        => await _audioService.Players.RetrieveAsync(guildId, channelId, PlayerFactory.Queued, Options.Create(playerOptions), retrieveOptions, cancellationToken);

    [SuppressMessage("Style", "IDE0072:Add missing cases", Justification = "Those are not needed.")]
    private static string PostPlayerRetrieveError(PlayerRetrieveStatus status, string? precondition)
    {
        return status switch
        {
            PlayerRetrieveStatus.BotNotConnected => "I'm not connected to a voice channel.",
            PlayerRetrieveStatus.PreconditionFailed when string.Equals(precondition, PlayerPrecondition.NotPaused.ToString(), StringComparison.Ordinal) => "I'm not paused.",
            PlayerRetrieveStatus.PreconditionFailed when string.Equals(precondition, PlayerPrecondition.NotPlaying.ToString(), StringComparison.Ordinal) => "I'm not playing music.",
            PlayerRetrieveStatus.PreconditionFailed when string.Equals(precondition, PlayerPrecondition.Paused.ToString(), StringComparison.Ordinal) => "I'm already paused.",
            PlayerRetrieveStatus.PreconditionFailed when string.Equals(precondition, PlayerPrecondition.Playing.ToString(), StringComparison.Ordinal) => "I'm already playing music.",
            _ => "An unknown error occurred while trying to retrieve the player."
        };
    }

    public Task<bool> CheckIfPlayedMusicIsStationAsync(SlashCommandContext context, string station, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentException.ThrowIfNullOrWhiteSpace(station);

        return CheckIfPlayedMusicIsStationCoreAsync(context, station, cancellationToken);
    }

    private async Task<bool> CheckIfPlayedMusicIsStationCoreAsync(SlashCommandContext context, string station, CancellationToken cancellationToken)
    {
        LavalinkPlayer? player = await GetLavalinkPlayerAsync(context, suppressResponse: true, ignoreVoice: true, cancellationToken: cancellationToken);

        if (player is null)
            return false;

        Uri? playedUri = player.CurrentTrack?.Uri;
        if (playedUri is null)
            return false;

        bool playingHls = playedUri.AbsolutePath.EndsWith(".m3u8", StringComparison.OrdinalIgnoreCase);
        string address = (playingHls)
            ? station.Replace("/listen/", "/hls/", StringComparison.OrdinalIgnoreCase)
            : station;

        return IsStreamOfStation(playedUri, new(address));
    }

    /// <summary>
    /// Says whether a stream is on the host of the station and below its path.
    /// </summary>
    public static bool IsStreamOfStation(Uri playedUri, Uri stationUri)
    {
        ArgumentNullException.ThrowIfNull(playedUri);
        ArgumentNullException.ThrowIfNull(stationUri);

        // The slash at the end keeps the station rock apart from the station rock2.
        string stationPath = $"{stationUri.AbsolutePath.TrimEnd('/')}/";

        return (Uri.Compare(playedUri, stationUri, UriComponents.Host, UriFormat.UriEscaped, StringComparison.OrdinalIgnoreCase) is 0) && playedUri.AbsolutePath.StartsWith(stationPath, StringComparison.OrdinalIgnoreCase);
    }

    public Task<bool> ClearQueueAsync(SlashCommandContext context, int position = -1, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(context);

        return ClearQueueCoreAsync(context, position, cancellationToken);
    }

    private async Task<bool> ClearQueueCoreAsync(SlashCommandContext context, int position, CancellationToken cancellationToken)
    {
        if (await GetLavalinkPlayerAsync(context, useDefault: false, cancellationToken: cancellationToken) is not QueuedLavalinkPlayer player)
            return false;

        if (position is -1)
        {
            await player.Queue.ClearAsync(cancellationToken);
        }
        else
        {
            await player.Queue.RemoveAtAsync(position, cancellationToken);
        }

        return true;
    }

    public Task<TimeSpan?> GetCurrentPositionAsync(SlashCommandContext context, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(context);

        return GetCurrentPositionCoreAsync(context, cancellationToken);
    }

    private async Task<TimeSpan?> GetCurrentPositionCoreAsync(SlashCommandContext context, CancellationToken cancellationToken)
    {
        try
        {
            return (await GetLavalinkPlayerAsync(context, useDefault: false, suppressResponse: true, ignoreVoice: true, cancellationToken: cancellationToken) is QueuedLavalinkPlayer player)
               ? player.Position?.Position
               : null;
        }
        catch (InvalidOperationException)
        {
            return TimeSpan.MinValue;
        }
    }

    public TimeSpan? GetCurrentPosition(ulong guildId)
    {
        ArgumentOutOfRangeException.ThrowIfZero(guildId);

        LavalinkPlayer? player = GetLavalinkPlayer(guildId);
        if (player is null)
            return null;

        try
        {
            return (player is QueuedLavalinkPlayer queuedPlayer)
                ? queuedPlayer.Position?.Position
                : player.Position?.Position;
        }
        catch (InvalidOperationException)
        {
            return TimeSpan.MinValue;
        }
    }

    public Task<IEnumerable<ITrackQueueItem>?> HistoryAsync(SlashCommandContext context, bool queue = false, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(context);

        return HistoryCoreAsync(context, queue, cancellationToken);
    }

    [SuppressMessage("Style", "IDE0046:Convert to conditional expression", Justification = "Code style")]
    private async Task<IEnumerable<ITrackQueueItem>?> HistoryCoreAsync(SlashCommandContext context, bool queue, CancellationToken cancellationToken)
    {
        if (await GetLavalinkPlayerAsync(context, useDefault: false, suppressResponse: true, ignoreVoice: true, cancellationToken: cancellationToken) is not QueuedLavalinkPlayer player)
            return [];

        return (queue) ? player.Queue : player.Queue.History;
    }

    public Task<bool> JoinChannelAsync(SlashCommandContext context, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(context);

        return JoinChannelCoreAsync(context, cancellationToken);
    }

    private async Task<bool> JoinChannelCoreAsync(SlashCommandContext context, CancellationToken cancellationToken)
    {
        LavalinkPlayer? player = await GetLavalinkPlayerAsync(context, connectToVoice: true, cancellationToken: cancellationToken);

        return player is not null;
    }

    public Task<LavalinkTrack?> NowPlayingAsync(SlashCommandContext context, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(context);

        return NowPlayingCoreAsync(context, cancellationToken);
    }

    private async Task<LavalinkTrack?> NowPlayingCoreAsync(SlashCommandContext context, CancellationToken cancellationToken)
    {
        try
        {
            return (await GetLavalinkPlayerAsync(context, useDefault: false, suppressResponse: true, cancellationToken: cancellationToken) is QueuedLavalinkPlayer player)
                ? player.CurrentTrack
                : null;
        }
        catch (InvalidOperationException)
        {
            return new() { Author = SoftwareSharedUtils.GetAppAuthors, Identifier = SoftwareSharedUtils.GetAppName, Title = "50 shades of no track." };
        }
    }

    public LavalinkTrack? NowPlaying(ulong guildId)
    {
        ArgumentOutOfRangeException.ThrowIfZero(guildId);
        LavalinkPlayer? player = GetLavalinkPlayer(guildId);
        if (player is null)
            return null;

        try
        {
            return (player is QueuedLavalinkPlayer queuedPlayer) ? queuedPlayer.CurrentTrack : player.CurrentTrack;
        }
        catch (InvalidOperationException)
        {
            return new() { Author = SoftwareSharedUtils.GetAppAuthors, Identifier = SoftwareSharedUtils.GetAppName, Title = "50 shades of no track." };
        }
    }

    public Task<bool> PauseAsync(SlashCommandContext context, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(context);

        return PauseCoreAsync(context, cancellationToken);
    }

    private async Task<bool> PauseCoreAsync(SlashCommandContext context, CancellationToken cancellationToken)
    {
        if (await GetLavalinkPlayerAsync(context, useDefault: false, cancellationToken: cancellationToken) is not QueuedLavalinkPlayer player)
            return false;

        await player.PauseAsync(cancellationToken);

        return true;
    }

    /// <summary>
    /// Checks the address of a link with the guard of every other connection before Lavalink gets it.
    /// </summary>
    /// <returns>What Lavalink gets, or <see langword="null"/> when the user got an answer that says why the bot does not play the track.</returns>
    private async Task<string?> ReadIdentifierAsync(SlashCommandContext context, string track, CancellationToken cancellationToken)
    {
        if (!TrackLink.IsLink(track))
            return track;

        string response = GeneralTextConstants.VoiceTrackNotLoaded;
        if (TrackLink.TryRead(track, out Uri? link))
        {
            try
            {
                // This method answers the user, so the operator needs no report of what a user tries.
                await _privateHostGuard.ResolveAsync(link.IdnHost, reportsRefusal: false, cancellationToken);

                return link.AbsoluteUri;
            }
            catch (PrivateHostException)
            {
                response = GeneralTextConstants.VoiceTrackPrivateHost;
            }
            catch (Exception exception) when (exception is SocketException or ArgumentException)
            {
                // The name has no address or is too long for one, so Lavalink could not load the track either.
            }
        }

        await context.EditResponseAsync(response);

        return null;
    }

    public Task<string?> PlayMusicAsync(SlashCommandContext context, string query, TrackSearchMode searchMode, float volume, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentException.ThrowIfNullOrWhiteSpace(query);

        return PlayMusicCoreAsync(context, query, searchMode, volume, cancellationToken);
    }

    private async Task<string?> PlayMusicCoreAsync(SlashCommandContext context, string query, TrackSearchMode searchMode, float volume, CancellationToken cancellationToken)
    {
        string? identifier = await ReadIdentifierAsync(context, query, cancellationToken);
        if (identifier is null)
            return null;

        if (await GetLavalinkPlayerAsync(context, useDefault: false, connectToVoice: true, cancellationToken: cancellationToken) is not QueuedLavalinkPlayer player)
            return null;

        TrackLoadOptions trackOptions = new()
        {
            CacheMode = CacheMode.Dynamic,
            SearchBehavior = StrictSearchBehavior.Passthrough,
            SearchMode = searchMode
        };

        TrackLoadResult tracks = await _audioService.Tracks.LoadTracksAsync(identifier, trackOptions, cancellationToken: cancellationToken);
        if (!tracks.IsSuccess)
        {
            await context.EditResponseAsync(GeneralTextConstants.VoiceTrackNotLoaded);
            return null;
        }

        if (player.CurrentTrack is null)
            await player.SetVolumeAsync(volume / 100f, cancellationToken);

        foreach (LavalinkTrack track in tracks.Tracks)
        {
            await player.PlayAsync(track, enqueue: true, cancellationToken: cancellationToken);
        }

        return (tracks.Tracks.Length is > 2)
            ? $"I queued the playlist **{tracks.Playlist?.Name}** with **{tracks.Tracks.Length}** tracks."
            : $"I queued **{tracks.Track.Title}** by **{tracks.Track.Author}**";
    }

    public Task<bool> PlayMountMusicAsync(SlashCommandContext context, string mountPoint, float volume, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentException.ThrowIfNullOrWhiteSpace(mountPoint);

        return PlayMountMusicCoreAsync(context, mountPoint, volume, cancellationToken);
    }

    private async Task<bool> PlayMountMusicCoreAsync(SlashCommandContext context, string mountPoint, float volume, CancellationToken cancellationToken)
    {
        string? identifier = await ReadIdentifierAsync(context, mountPoint, cancellationToken);
        if (identifier is null)
            return false;

        LavalinkPlayer? player = await GetLavalinkPlayerAsync(context, connectToVoice: true, cancellationToken: cancellationToken);
        if (player is null)
            return false;

        TrackLoadOptions trackOptions = new()
        {
            CacheMode = CacheMode.Bypass,
            SearchBehavior = StrictSearchBehavior.Passthrough,
            SearchMode = TrackSearchMode.None
        };

        LavalinkTrack? track = await _audioService.Tracks.LoadTrackAsync(identifier, trackOptions, cancellationToken: cancellationToken);
        if (track is null)
        {
            await context.EditResponseAsync("An error occurred while trying to load the track.");
            return false;
        }

        if (player.CurrentTrack is null)
            await player.SetVolumeAsync(volume / 100f, cancellationToken);

        await player.PlayAsync(track, cancellationToken: cancellationToken);

        return true;
    }

    public Task<bool> ResumeAsync(SlashCommandContext context, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(context);

        return ResumeCoreAsync(context, cancellationToken);
    }

    private async Task<bool> ResumeCoreAsync(SlashCommandContext context, CancellationToken cancellationToken)
    {
        if (await GetLavalinkPlayerAsync(context, useDefault: false, cancellationToken: cancellationToken) is not QueuedLavalinkPlayer player)
            return false;

        await player.ResumeAsync(cancellationToken);

        return true;
    }

    public Task<bool> SetVolumeAsync(SlashCommandContext context, float volume, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(context);

        return SetVolumeCoreAsync(context, volume, cancellationToken);
    }

    private async Task<bool> SetVolumeCoreAsync(SlashCommandContext context, float volume, CancellationToken cancellationToken)
    {
        LavalinkPlayer? player = await GetLavalinkPlayerAsync(context, cancellationToken: cancellationToken);
        if (player is null)
            return false;

        await player.SetVolumeAsync(volume / 100f, cancellationToken);

        return true;
    }

    public Task<bool> SkipSongAsync(SlashCommandContext context, int count = 1, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(context);

        return SkipSongCoreAsync(context, count, cancellationToken);
    }

    private async Task<bool> SkipSongCoreAsync(SlashCommandContext context, int count, CancellationToken cancellationToken)
    {
        if (await GetLavalinkPlayerAsync(context, useDefault: false, suppressResponse: true, cancellationToken: cancellationToken) is not QueuedLavalinkPlayer player)
            return false;

        await player.SkipAsync(count, cancellationToken);

        return true;
    }

    public Task<bool> StopMusicAsync(SlashCommandContext context, bool disconnect = false, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(context);

        return StopMusicCoreAsync(context, disconnect, cancellationToken);
    }

    private async Task<bool> StopMusicCoreAsync(SlashCommandContext context, bool disconnect, CancellationToken cancellationToken)
    {
        LavalinkPlayer? player = await GetLavalinkPlayerAsync(context, cancellationToken: cancellationToken);
        if (player is null)
            return false;

        await player.StopAsync(cancellationToken);
        if (disconnect)
            await player.DisconnectAsync(cancellationToken);

        return true;
    }
}
