using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Linq;
using System.Net.Http;
using System.Threading.Tasks;

using AzzyBot.Bot.Autocompletes.AzuraCast;
using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Choices.General;
using AzzyBot.Bot.Choices.MusicStreaming;
using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Enums.General;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.MusicStreaming;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;
using DSharpPlus.Exceptions;

using Lavalink4NET.Players;
using Lavalink4NET.Tracks;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Commands.MusicStreaming;

[Command("player")]
[RequireGuild]
[RequirePermissions(botPermissions: [DiscordPermission.Connect, DiscordPermission.Speak], userPermissions: [DiscordPermission.Connect])]
[ModuleActivatedCheck([AzzyModules.LegalTerms])]
public sealed class PlayerGroup(ILogger<PlayerGroup> logger, IAzuraCastApiService azuraCastApi, IDbActions dbActions, IMusicStreamingService musicStreamingService)
{
    private readonly ILogger<PlayerGroup> _logger = logger;
    private readonly IAzuraCastApiService _azuraCastApi = azuraCastApi;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IMusicStreamingService _musicStreamingService = musicStreamingService;
    private static readonly string AppName = SoftwareSharedUtils.GetAppName;

    [Command("change-volume")]
    [Description("Change the volume of the played music.")]
    public ValueTask ChangeVolumeAsync
    (
        SlashCommandContext context,
        [Description("The volume you want to set.")] int volume,
        [Description("Whether the volume should be saved for future use.")][SlashChoiceProvider<BooleanYesNoStateProvider>] int saveState = 0
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return ChangeVolumeCoreAsync(context, context.Guild, volume, saveState);
    }

    private async ValueTask ChangeVolumeCoreAsync(SlashCommandContext context, DiscordGuild guild, int volume, int saveState)
    {
        _logger.CommandRequested(nameof(ChangeVolumeAsync), context.User.Username);

        if (volume is < 0 or > 100)
        {
            await context.RespondAsync(GeneralTextConstants.VolumeInvalid, ephemeral: true);
            return;
        }

        if (!await _musicStreamingService.SetVolumeAsync(context, volume))
            return;

        string message = string.Create(CultureConstants.UserText, $"I set the volume to {volume}%.");
        if (saveState is 1)
        {
            MusicStreamingEntity? musicStreaming = await _dbActions.ReadMusicStreamingAsync(guild.Id);
            if (musicStreaming is null)
            {
                await _dbActions.CreateMusicStreamingAsync(guild.Id, volume: volume);
            }
            else
            {
                await _dbActions.UpdateMusicStreamingAsync(guild.Id, volume: volume);
            }

            message += " I also saved this volume level for future use.";
        }

        await context.EditResponseAsync(message);
    }

    [Command("history")]
    [Description("Show the already played song history for this server.")]
    public ValueTask HistoryAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        return HistoryCoreAsync(context);
    }

    private async ValueTask HistoryCoreAsync(SlashCommandContext context)
    {
        _logger.CommandRequested(nameof(HistoryAsync), context.User.Username);

        IEnumerable<ITrackQueueItem>? history = await _musicStreamingService.HistoryAsync(context);
        if (history?.Any() is not true)
        {
            await context.EditResponseAsync("There is no song history.");
            return;
        }

        DiscordEmbed embed = EmbedBuilder.BuildMusicStreamingHistoryEmbed(history);
        await context.EditResponseAsync(embed);
    }

    [Command("join")]
    [Description("Join the voice channel.")]
    public ValueTask JoinAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));
        ArgumentNullException.ThrowIfNull(context.Member, nameof(context));

        return JoinCoreAsync(context, context.Guild, context.Member);
    }

    private async ValueTask JoinCoreAsync(SlashCommandContext context, DiscordGuild guild, DiscordMember member)
    {
        _logger.CommandRequested(nameof(JoinAsync), context.User.Username);

        if (member.VoiceState?.ChannelId is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.VoiceNoUser);
            return;
        }

        DiscordChannel? channel = await member.VoiceState.GetChannelAsync();
        if (channel?.Users.Contains(await guild.GetMemberAsync(context.Client.CurrentUser.Id)) is true)
        {
            await context.EditResponseAsync(GeneralTextConstants.VoiceAlreadyIn);
            return;
        }

        if (!await _musicStreamingService.JoinChannelAsync(context))
            return;

        await context.EditResponseAsync(GeneralTextConstants.VoiceJoined);
    }

    [Command("leave")]
    [Description("Leave the voice channel.")]
    public ValueTask LeaveAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        return LeaveCoreAsync(context);
    }

    private async ValueTask LeaveCoreAsync(SlashCommandContext context)
    {
        _logger.CommandRequested(nameof(LeaveAsync), context.User.Username);

        if (!await _musicStreamingService.StopMusicAsync(context, disconnect: true))
            return;

        await context.EditResponseAsync(GeneralTextConstants.VoiceLeft);
    }

    [Command("now-playing")]
    [Description("Show the song which is playing right now.")]
    public ValueTask NowPlayingAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        return NowPlayingCoreAsync(context);
    }

    private async ValueTask NowPlayingCoreAsync(SlashCommandContext context)
    {
        _logger.CommandRequested(nameof(NowPlayingAsync), context.User.Username);

        LavalinkTrack? track = await _musicStreamingService.NowPlayingAsync(context);
        TimeSpan? position = await _musicStreamingService.GetCurrentPositionAsync(context);
        if (track is null || position is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.VoiceNothingPlaying);
            return;
        }

        if ((string.Equals(track.Author, SoftwareSharedUtils.GetAppAuthors, StringComparison.OrdinalIgnoreCase) || string.Equals(track.Identifier, SoftwareSharedUtils.GetAppName, StringComparison.OrdinalIgnoreCase)) && position == TimeSpan.MinValue)
        {
            await context.EditResponseAsync(GeneralTextConstants.VoicePlayingAzuraCast);
            return;
        }

        DiscordEmbed embed = EmbedBuilder.BuildMusicStreamingNowPlayingEmbed(track, position);

        await context.EditResponseAsync(embed);
    }

    [Command("pause")]
    [Description("Pause the current played song.")]
    public ValueTask PauseAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        return PauseCoreAsync(context);
    }

    private async ValueTask PauseCoreAsync(SlashCommandContext context)
    {
        _logger.CommandRequested(nameof(PauseAsync), context.User.Username);

        LavalinkTrack? track = await _musicStreamingService.NowPlayingAsync(context);
        if (track is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.VoiceNothingPlaying);
            return;
        }

        if (string.Equals(track.Author, AppName, StringComparison.OrdinalIgnoreCase) && string.Equals(track.Title, AppName, StringComparison.OrdinalIgnoreCase) && string.Equals(track.Identifier, AppName, StringComparison.OrdinalIgnoreCase))
        {
            await context.EditResponseAsync(GeneralTextConstants.VoicePlayingAzuraCast);
            return;
        }

        if (!await _musicStreamingService.PauseAsync(context))
            return;

        await context.EditResponseAsync("The music has been paused.");
    }

    [Command("play")]
    [Description("Choose a provider and play the track via the url.")]
    public ValueTask PlayAsync
    (
        SlashCommandContext context,
        [Description("The provider you want to search for.")][SlashChoiceProvider<MusicStreamingPlatformProvider>] string provider,
        [Description("The url of the track you want to play.")] string track,
        [Description("The volume which should be set. This is only respected when no music is being played.")] int volume = 50
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return PlayCoreAsync(context, context.Guild, provider, track, volume);
    }

    private async ValueTask PlayCoreAsync(SlashCommandContext context, DiscordGuild guild, string provider, string track, int volume)
    {
        _logger.CommandRequested(nameof(PlayAsync), context.User.Username);

        if (volume is not 50)
        {
            MusicStreamingEntity? musicStreaming = await _dbActions.ReadMusicStreamingAsync(guild.Id);
            if (musicStreaming is null)
            {
                _logger.DatabaseMusicStreamingNotFound(guild.Id);
                await context.EditResponseAsync(GeneralTextConstants.InstanceNotFound);
                return;
            }

            volume = musicStreaming.Volume;
        }

        if (volume is < 0 or > 100)
        {
            await context.RespondAsync(GeneralTextConstants.VolumeInvalid, ephemeral: true);
            return;
        }

        string? text = await _musicStreamingService.PlayMusicAsync(context, track, new(provider), volume);
        if (string.IsNullOrEmpty(text))
            return;

        await context.EditResponseAsync(text);
    }

    [Command("play-mount")]
    [Description("Choose a mount point of the station to play it.")]
    [ModuleActivatedCheck([AzzyModules.AzuraCast])]
    [AzuraCastOnlineCheck]
    public ValueTask PlayMountAsync
    (
        SlashCommandContext context,
        [Description("The station you want play.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("The mount point of the station.")][SlashAutoCompleteProvider<AzuraCastMountAutocomplete>] int mountPoint,
        [Description("The volume which should be set. This is only respected when no music is being played.")] int volume = 50
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return PlayMountCoreAsync(context, context.Guild, station, mountPoint, volume);
    }

    private async ValueTask PlayMountCoreAsync(SlashCommandContext context, DiscordGuild guild, int station, int mountPoint, int volume)
    {
        _logger.CommandRequested(nameof(PlayMountAsync), context.User.Username);

        if (volume is not 50)
        {
            MusicStreamingEntity? musicStreaming = await _dbActions.ReadMusicStreamingAsync(guild.Id);
            if (musicStreaming is null)
            {
                _logger.DatabaseMusicStreamingNotFound(guild.Id);
                await context.EditResponseAsync(GeneralTextConstants.InstanceNotFound);
                return;
            }

            volume = musicStreaming.Volume;
        }

        if (volume is < 0 or > 100)
        {
            await context.RespondAsync(GeneralTextConstants.VolumeInvalid, ephemeral: true);
            return;
        }

        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guild.Id, loadStations: true);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guild.Id);
            await context.EditResponseAsync(GeneralTextConstants.InstanceNotFound);
            return;
        }

        AzuraCastStationEntity? azuraCastStation = azuraCast.Stations.FirstOrDefault(s => s.StationId == station);
        if (azuraCastStation is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(guild.Id, azuraCast.Id, station);
            await context.EditResponseAsync(GeneralTextConstants.StationNotFound);
            return;
        }

        string apiKey = (!string.IsNullOrEmpty(azuraCastStation.ApiKey))
            ? Crypto.Decrypt(azuraCastStation.ApiKey)
            : Crypto.Decrypt(azuraCast.AdminApiKey);

        Uri baseUrl = new(Crypto.Decrypt(azuraCast.BaseUrl));

        AzuraNowPlayingData? nowPlaying;
        try
        {
            nowPlaying = await _azuraCastApi.GetNowPlayingAsync(baseUrl, apiKey, station)
                ?? throw new HttpRequestException("NowPlaying is null.");
        }
        catch (HttpRequestException)
        {
            await context.EditResponseAsync(GeneralTextConstants.StationOffline);
            return;
        }

        string? mount = (mountPoint is 0)
            ? nowPlaying.Station.HlsUrl
            : nowPlaying.Station.Mounts.FirstOrDefault(m => m.Id == mountPoint)?.Url;

        if (mount is null)
        {
            string response = (mountPoint is 0)
                ? GeneralTextConstants.HlsNotAvailable
                : GeneralTextConstants.MountPointNotFound;

            await context.EditResponseAsync(response);
            return;
        }

        if (!await _musicStreamingService.PlayMountMusicAsync(context, mount, volume))
            return;

        await context.EditResponseAsync(GeneralTextConstants.VoicePlayMount.Replace("%station%", nowPlaying.Station.Name, StringComparison.OrdinalIgnoreCase));
    }

    [Command("queue")]
    [Description("Shows the songs which will be played after this one.")]
    public ValueTask QueueAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        return QueueCoreAsync(context);
    }

    private async ValueTask QueueCoreAsync(SlashCommandContext context)
    {
        _logger.CommandRequested(nameof(QueueAsync), context.User.Username);

        IEnumerable<ITrackQueueItem>? history = await _musicStreamingService.HistoryAsync(context, queue: true);
        if (history?.Any() is not true)
        {
            await context.EditResponseAsync("There are no upcoming songs.");
            return;
        }

        DiscordEmbed embed = EmbedBuilder.BuildMusicStreamingHistoryEmbed(history, isQueue: true);
        await context.EditResponseAsync(embed);
    }

    [Command("queue-clear")]
    [Description("Clears the whole queue or only one song from it.")]
    public ValueTask QueueClearAsync
    (
        SlashCommandContext context,
        [Description("The number of the song which you want to clear. Use the queue command first to get all song numbers.")] int songNumber = -1
    )
    {
        ArgumentNullException.ThrowIfNull(context);

        return QueueClearCoreAsync(context, songNumber);
    }

    private async ValueTask QueueClearCoreAsync(SlashCommandContext context, int songNumber)
    {
        _logger.CommandRequested(nameof(QueueClearAsync), context.User.Username);

        if (!await _musicStreamingService.ClearQueueAsync(context, songNumber))
            return;

        string response = (songNumber is -1)
            ? "The queue was cleared successfully."
            : string.Create(CultureConstants.UserText, $"I removed the song with the number **{songNumber}**.");

        await context.EditResponseAsync(response);
    }

    [Command("resume")]
    [Description("Resume the paused player and play music again.")]
    public ValueTask ResumeAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        return ResumeCoreAsync(context);
    }

    private async ValueTask ResumeCoreAsync(SlashCommandContext context)
    {
        _logger.CommandRequested(nameof(ResumeAsync), context.User.Username);

        LavalinkTrack? track = await _musicStreamingService.NowPlayingAsync(context);
        if (track is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.VoiceNothingPlaying);
            return;
        }

        if (string.Equals(track.Author, AppName, StringComparison.OrdinalIgnoreCase) && string.Equals(track.Title, AppName, StringComparison.OrdinalIgnoreCase) && string.Equals(track.Identifier, AppName, StringComparison.OrdinalIgnoreCase))
        {
            await context.EditResponseAsync(GeneralTextConstants.VoicePlayingAzuraCast);
            return;
        }

        if (!await _musicStreamingService.ResumeAsync(context))
            return;

        await context.EditResponseAsync("The music has been resumed!");
    }

    [Command("skip")]
    [Description("Skip the current played song and go over to the next one")]
    public ValueTask SkipAsync
    (
        SlashCommandContext context,
        [Description("Specify how many songs you want to skip.")] int count = 1
    )
    {
        ArgumentNullException.ThrowIfNull(context);

        return SkipCoreAsync(context, count);
    }

    private async ValueTask SkipCoreAsync(SlashCommandContext context, int count)
    {
        _logger.CommandRequested(nameof(SkipAsync), context.User.Username);

        LavalinkTrack? track = await _musicStreamingService.NowPlayingAsync(context);
        if (track is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.VoiceNothingPlaying);
            return;
        }

        if (string.Equals(track.Author, AppName, StringComparison.OrdinalIgnoreCase) && string.Equals(track.Title, AppName, StringComparison.OrdinalIgnoreCase) && string.Equals(track.Identifier, AppName, StringComparison.OrdinalIgnoreCase))
        {
            await context.EditResponseAsync(GeneralTextConstants.VoicePlayingAzuraCast);
            return;
        }

        if (!await _musicStreamingService.SkipSongAsync(context, count))
            return;

        string songWord = (count is 1) ? "song" : "songs";
        string responseText = string.Create(CultureConstants.UserText, $"I skipped **{count}** {songWord}.");
        await context.EditResponseAsync(responseText);
    }

    [Command("stop")]
    [Description("Stop the music.")]
    public ValueTask StopAsync
    (
        SlashCommandContext context,
        [Description("Leave the voice channel.")][SlashChoiceProvider<BooleanYesNoStateProvider>] int leave = 0
    )
    {
        ArgumentNullException.ThrowIfNull(context);

        return StopCoreAsync(context, leave);
    }

    private async ValueTask StopCoreAsync(SlashCommandContext context, int leave)
    {
        _logger.CommandRequested(nameof(StopAsync), context.User.Username);

        bool leaving = leave is 1;
        if (!await _musicStreamingService.StopMusicAsync(context, leaving))
            return;

        string response = (leaving) ? GeneralTextConstants.VoiceStopLeft : GeneralTextConstants.VoiceStop;

        await context.EditResponseAsync(response);
    }

    [Command("streaming-nowplaying-embed")]
    [Description("Configure the channel where the now playing embed should be sent. Leave empty to remove it.")]
    public ValueTask StreamingNowPlayingEmbedAsync
    (
        SlashCommandContext context,
        [Description("The channel where the now playing embed should be sent.")] DiscordChannel? channel = null
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return StreamingNowPlayingEmbedCoreAsync(context, context.Guild, channel);
    }

    private async ValueTask StreamingNowPlayingEmbedCoreAsync(SlashCommandContext context, DiscordGuild guild, DiscordChannel? channel)
    {
        _logger.CommandRequested(nameof(StreamingNowPlayingEmbedAsync), context.User.Username);

        string response = string.Empty;

        MusicStreamingEntity? musicStreaming = await _dbActions.ReadMusicStreamingAsync(guild.Id);
        if (channel is null && musicStreaming is not null)
        {
            if (musicStreaming.NowPlayingEmbedChannelId is 0)
            {
                response = "There is no now playing embed channel set for music streaming.";
            }
            else
            {
                DiscordChannel? oldChannel = await guild.GetChannelAsync(musicStreaming.NowPlayingEmbedChannelId);
                if (oldChannel is null)
                {
                    response = "The currently set now playing embed channel does not exist anymore.";
                }
                else
                {
                    DiscordMessage? oldMessage = await oldChannel.GetMessageAsync(musicStreaming.NowPlayingEmbedMessageId);
                    if (oldMessage is not null)
                    {
                        try
                        {
                            await oldMessage.DeleteAsync();
                        }
                        catch (NotFoundException)
                        {
                            response = "The currently set now playing embed message does not exist anymore.";
                        }
                    }
                }
            }
        }

        if (musicStreaming is null)
        {
            await _dbActions.CreateMusicStreamingAsync(guild.Id, nowPlayingEmbedChannelId: channel?.Id ?? 0, nowPlayingEmbedMessageId: 0);
        }
        else
        {
            await _dbActions.UpdateMusicStreamingAsync(guild.Id, nowPlayingEmbedChannelId: channel?.Id ?? 0, nowPlayingEmbedMessageId: 0);
        }

        if (string.IsNullOrEmpty(response))
        {
            response = (channel is null)
                ? "I removed the now playing embed message and the configuration for the channel of music streaming."
                : $"I set the now playing embed channel to **{channel.Mention}** for music streaming.";
        }

        await context.EditResponseAsync(response);
    }
}
