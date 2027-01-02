using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Net.Sockets;
using System.Threading.Tasks;

using AzzyBot.Bot.Exceptions;
using AzzyBot.Bot.Helpers;
using AzzyBot.Bot.Logging;
using AzzyBot.Bot.Services.Interfaces;
using AzzyBot.Bot.Services.Modules.Interfaces;
using AzzyBot.Core.Utilities;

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

namespace AzzyBot.Bot.Services.Modules;

public sealed class MusicStreamingService(IAudioService audioService, ILogger<MusicStreamingService> logger, IDiscordBotService botService, IPrivateHostGuard privateHostGuard) : IMusicStreamingService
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

    private async Task<LavalinkPlayer?> GetLavalinkPlayerAsync(SlashCommandContext context, bool useDefault = true, bool connectToVoice = false, bool suppressResponse = false, bool ignoreVoice = false)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild);
        ArgumentNullException.ThrowIfNull(context.Member);

        if (context.Member.VoiceState is null)
        {
            _logger.UserNotConnected(context.User.Username);

            if (!suppressResponse)
                await context.EditResponseAsync(GeneralStrings.VoiceNotConnected);

            if (!ignoreVoice)
                return null;
        }

        ulong? channelId = context.Member.VoiceState?.ChannelId;
        if (channelId is null)
            _logger.UserNotConnectedSetChannelId();

        bool notConnecting = false;
        if (channelId is null)
        {
            if (!suppressResponse)
                await context.EditResponseAsync(GeneralStrings.VoiceNoUser);

            return null;
        }
        else if (channelId is not 0)
        {
            DiscordMember? bot = await _botService.GetDiscordMemberAsync(context.Guild.Id);
            if (bot is null)
            {
                _logger.DiscordItemNotFound(nameof(DiscordMember), context.Guild.Id);
                notConnecting = true;
            }
            else if (!await _botService.CheckChannelPermissionsAsync(bot, channelId.Value, [DiscordPermission.Connect, DiscordPermission.Speak, DiscordPermission.ViewChannel]))
            {
                notConnecting = true;
            }
        }

        if (notConnecting)
        {
            if (!suppressResponse)
                await context.EditResponseAsync("I don't have permission to connect to the voice channel.");

            return null;
        }

        PlayerResult<LavalinkPlayer> defaultPlayer;
        PlayerResult<QueuedLavalinkPlayer> queuedPlayer;
        PlayerRetrieveOptions retrieveOptions = new((connectToVoice) ? PlayerChannelBehavior.Join : PlayerChannelBehavior.None, (ignoreVoice) ? MemberVoiceStateBehavior.Ignore : MemberVoiceStateBehavior.RequireSame);

        string errorMessage;
        if (useDefault)
        {
            LavalinkPlayerOptions defaultPlayerOptions = new()
            {
                DisconnectOnDestroy = true,
                SelfDeaf = true
            };

            defaultPlayer = await GetLavalinkDefaultPlayerAsync(context.Guild.Id, channelId.Value, defaultPlayerOptions, retrieveOptions);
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

            queuedPlayer = await GetLavalinkQueuedPlayerAsync(context.Guild.Id, channelId.Value, queuedPlayerOptions, retrieveOptions);
            if (queuedPlayer.IsSuccess)
                return queuedPlayer.Player;

            errorMessage = PostPlayerRetrieveError(queuedPlayer.Status, queuedPlayer.Precondition?.ToString());
        }

        if (!suppressResponse)
            await context.EditResponseAsync(errorMessage);

        return null;
    }

    private ValueTask<PlayerResult<LavalinkPlayer>> GetLavalinkDefaultPlayerAsync(ulong guildId, ulong channelId, LavalinkPlayerOptions playerOptions, in PlayerRetrieveOptions retrieveOptions)
    {
        ArgumentNullException.ThrowIfNull(playerOptions);

        return _audioService.Players.RetrieveAsync(guildId, channelId, PlayerFactory.Default, Options.Create(playerOptions), retrieveOptions);
    }

    private ValueTask<PlayerResult<QueuedLavalinkPlayer>> GetLavalinkQueuedPlayerAsync(ulong guildId, ulong channelId, QueuedLavalinkPlayerOptions playerOptions, in PlayerRetrieveOptions retrieveOptions)
    {
        ArgumentNullException.ThrowIfNull(playerOptions);

        return _audioService.Players.RetrieveAsync(guildId, channelId, PlayerFactory.Queued, Options.Create(playerOptions), retrieveOptions);
    }

    [SuppressMessage("Style", "IDE0072:Add missing cases", Justification = "Those are not needed.")]
    private static string PostPlayerRetrieveError(PlayerRetrieveStatus status, string? precondition)
    {
        return status switch
        {
            PlayerRetrieveStatus.BotNotConnected => "I'm not connected to a voice channel.",
            PlayerRetrieveStatus.PreconditionFailed when precondition == PlayerPrecondition.NotPaused.ToString() => "I'm not paused.",
            PlayerRetrieveStatus.PreconditionFailed when precondition == PlayerPrecondition.NotPlaying.ToString() => "I'm not playing music.",
            PlayerRetrieveStatus.PreconditionFailed when precondition == PlayerPrecondition.Paused.ToString() => "I'm already paused.",
            PlayerRetrieveStatus.PreconditionFailed when precondition == PlayerPrecondition.Playing.ToString() => "I'm already playing music.",
            _ => "An unknown error occurred while trying to retrieve the player."
        };
    }

    public async Task<bool> CheckIfPlayedMusicIsStationAsync(SlashCommandContext context, string station)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentException.ThrowIfNullOrWhiteSpace(station);

        LavalinkPlayer? player = await GetLavalinkPlayerAsync(context, suppressResponse: true, ignoreVoice: true);

        // Guild has no player
        if (player is null)
            return false;

        // Player doesn't play anything
        Uri? playedUri = player.CurrentTrack?.Uri;
        if (playedUri is null)
            return false;

        bool playingHls = playedUri.AbsolutePath.EndsWith(".m3u8", StringComparison.OrdinalIgnoreCase);
        Uri stationUri = new((playingHls) ? station.Replace("/listen/", "/hls/", StringComparison.OrdinalIgnoreCase) : station);

        return (Uri.Compare(playedUri, stationUri, UriComponents.Host, UriFormat.UriEscaped, StringComparison.OrdinalIgnoreCase) is 0) && playedUri.AbsolutePath.StartsWith(stationUri.AbsolutePath, StringComparison.OrdinalIgnoreCase);
    }

    public async Task<bool> ClearQueueAsync(SlashCommandContext context, int position = -1)
    {
        ArgumentNullException.ThrowIfNull(context);

        if (await GetLavalinkPlayerAsync(context, useDefault: false) is not QueuedLavalinkPlayer player)
            return false;

        if (position is -1)
        {
            await player.Queue.ClearAsync();
        }
        else
        {
            await player.Queue.RemoveAtAsync(position);
        }

        return true;
    }

    public async Task<TimeSpan?> GetCurrentPositionAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        try
        {
            return (await GetLavalinkPlayerAsync(context, useDefault: false, suppressResponse: true, ignoreVoice: true) is QueuedLavalinkPlayer player)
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
            return (player is QueuedLavalinkPlayer queuedPlayer) ? queuedPlayer.Position?.Position : player.Position?.Position;
        }
        catch (InvalidOperationException)
        {
            return TimeSpan.MinValue;
        }
    }

    [SuppressMessage("Style", "IDE0046:Convert to conditional expression", Justification = "Code style")]
    public async Task<IEnumerable<ITrackQueueItem>?> HistoryAsync(SlashCommandContext context, bool queue = false)
    {
        ArgumentNullException.ThrowIfNull(context);

        if (await GetLavalinkPlayerAsync(context, useDefault: false, suppressResponse: true, ignoreVoice: true) is not QueuedLavalinkPlayer player)
            return [];

        return (queue) ? player.Queue : player.Queue.History;
    }

    public async Task<bool> JoinChannelAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        LavalinkPlayer? player = await GetLavalinkPlayerAsync(context, connectToVoice: true);

        return player is not null;
    }

    public async Task<LavalinkTrack?> NowPlayingAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        try
        {
            return (await GetLavalinkPlayerAsync(context, useDefault: false, suppressResponse: true) is QueuedLavalinkPlayer player)
                ? player.CurrentTrack
                : null;
        }
        catch (InvalidOperationException)
        {
            return new() { Author = SoftwareStats.GetAppAuthors, Identifier = SoftwareStats.GetAppName, Title = "50 shades of no track." };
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
            return new() { Author = SoftwareStats.GetAppAuthors, Identifier = SoftwareStats.GetAppName, Title = "50 shades of no track." };
        }
    }

    public async Task<bool> PauseAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        if (await GetLavalinkPlayerAsync(context, useDefault: false) is not QueuedLavalinkPlayer player)
            return false;

        await player.PauseAsync();

        return true;
    }

    /// <summary>
    /// Checks the address of a link with the guard of every other connection before Lavalink gets it.
    /// </summary>
    /// <returns>What Lavalink gets, or <see langword="null"/> when the user got an answer that says why the bot does not play the track.</returns>
    private async Task<string?> ReadIdentifierAsync(SlashCommandContext context, string track)
    {
        if (!TrackLink.IsLink(track))
            return track;

        string response = GeneralStrings.VoiceTrackNotLoaded;
        if (TrackLink.TryRead(track, out Uri? link))
        {
            try
            {
                // The user gets the answer below, so the operator needs no report of what a user tries.
                await _privateHostGuard.ResolveAsync(link.IdnHost, reportsRefusal: false);

                return link.AbsoluteUri;
            }
            catch (PrivateHostException)
            {
                response = GeneralStrings.VoiceTrackPrivateHost;
            }
            catch (Exception exception) when (exception is SocketException or ArgumentException)
            {
                // The name has no address or is too long for one, so Lavalink could not load the track either.
            }
        }

        await context.EditResponseAsync(response);

        return null;
    }

    public async Task<string?> PlayMusicAsync(SlashCommandContext context, string query, TrackSearchMode searchMode, float volume)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentException.ThrowIfNullOrWhiteSpace(query);

        string? identifier = await ReadIdentifierAsync(context, query);
        if (identifier is null)
            return null;

        if (await GetLavalinkPlayerAsync(context, useDefault: false, connectToVoice: true) is not QueuedLavalinkPlayer player)
            return null;

        TrackLoadOptions trackOptions = new()
        {
            CacheMode = CacheMode.Dynamic,
            SearchBehavior = StrictSearchBehavior.Passthrough,
            SearchMode = searchMode
        };

        TrackLoadResult tracks = await _audioService.Tracks.LoadTracksAsync(identifier, trackOptions);
        if (!tracks.IsSuccess)
        {
            await context.EditResponseAsync(GeneralStrings.VoiceTrackNotLoaded);
            return null;
        }

        if (player.CurrentTrack is null)
            await player.SetVolumeAsync(volume / 100f);

        foreach (LavalinkTrack track in tracks.Tracks)
        {
            await player.PlayAsync(track, true);
        }

        return (tracks.Tracks.Length > 2) ? $"I queued the playlist **{tracks.Playlist?.Name}** with **{tracks.Tracks.Length}** tracks." : $"I queued **{tracks.Track.Title}** by **{tracks.Track.Author}**";
    }

    public async Task<bool> PlayMountMusicAsync(SlashCommandContext context, string mountPoint, float volume)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentException.ThrowIfNullOrWhiteSpace(mountPoint);

        string? identifier = await ReadIdentifierAsync(context, mountPoint);
        if (identifier is null)
            return false;

        LavalinkPlayer? player = await GetLavalinkPlayerAsync(context, connectToVoice: true);
        if (player is null)
            return false;

        TrackLoadOptions trackOptions = new()
        {
            CacheMode = CacheMode.Bypass,
            SearchBehavior = StrictSearchBehavior.Passthrough,
            SearchMode = TrackSearchMode.None
        };

        LavalinkTrack? track = await _audioService.Tracks.LoadTrackAsync(identifier, trackOptions);
        if (track is null)
        {
            await context.EditResponseAsync("An error occurred while trying to load the track.");
            return false;
        }

        if (player.CurrentTrack is null)
            await player.SetVolumeAsync(volume / 100f);

        await player.PlayAsync(track);

        return true;
    }

    public async Task<bool> ResumeAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        if (await GetLavalinkPlayerAsync(context, useDefault: false) is not QueuedLavalinkPlayer player)
            return false;

        await player.ResumeAsync();

        return true;
    }

    public async Task<bool> SetVolumeAsync(SlashCommandContext context, float volume)
    {
        ArgumentNullException.ThrowIfNull(context);

        LavalinkPlayer? player = await GetLavalinkPlayerAsync(context);
        if (player is null)
            return false;

        await player.SetVolumeAsync(volume / 100f);

        return true;
    }

    public async Task<bool> SkipSongAsync(SlashCommandContext context, int count = 1)
    {
        ArgumentNullException.ThrowIfNull(context);

        if (await GetLavalinkPlayerAsync(context, useDefault: false, suppressResponse: true) is not QueuedLavalinkPlayer player)
            return false;

        await player.SkipAsync(count);

        return true;
    }

    public async Task<bool> StopMusicAsync(SlashCommandContext context, bool disconnect = false)
    {
        ArgumentNullException.ThrowIfNull(context);

        LavalinkPlayer? player = await GetLavalinkPlayerAsync(context);
        if (player is null)
            return false;

        await player.StopAsync();
        if (disconnect)
            await player.DisconnectAsync();

        return true;
    }
}
