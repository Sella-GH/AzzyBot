using System;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.MusicStreaming;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using DSharpPlus.Entities;
using DSharpPlus.Exceptions;

using Lavalink4NET.Tracks;

using Microsoft.Extensions.Logging;

using NCronJob;

namespace AzzyBot.Bot.CronJobs.MusicStreaming;

internal sealed class MusicStreamingPersistentNowPlayingJob(ILogger<MusicStreamingPersistentNowPlayingJob> logger, IMusicStreamingService musicStreaming, IDbActions dbActions, IDiscordBotService botService, TimeProvider timeProvider) : IJob
{
    private readonly ILogger<MusicStreamingPersistentNowPlayingJob> _logger = logger;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly IMusicStreamingService _musicStreaming = musicStreaming;
    private readonly TimeProvider _timeProvider = timeProvider;

    public async Task RunAsync(IJobExecutionContext context, CancellationToken token)
    {
        try
        {
            IReadOnlyList<MusicStreamingEntity> musicStreams = await _dbActions.ReadMusicStreamingAsync(loadGuild: true, cancellationToken: token);
            if (musicStreams.Count is 0)
                return;

            foreach (MusicStreamingEntity stream in musicStreams)
            {
                token.ThrowIfCancellationRequested();
                await UpdateNowPlayingEmbedAsync(stream);
            }
        }
        catch (Exception exception) when (exception is not OperationCanceledException || !token.IsCancellationRequested)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }

    private Task UpdateNowPlayingEmbedAsync(MusicStreamingEntity stream)
    {
        ArgumentNullException.ThrowIfNull(stream);

        return UpdateNowPlayingEmbedCoreAsync(stream);
    }

    private async Task UpdateNowPlayingEmbedCoreAsync(MusicStreamingEntity stream)
    {
        if (stream.NowPlayingEmbedChannelId is <= 0)
            return;

        DiscordChannel? channel = await _botService.GetDiscordChannelAsync(stream.NowPlayingEmbedChannelId);
        if (channel is null)
        {
            _logger.DiscordItemNotFound(nameof(DiscordChannel), stream.Guild.UniqueId);
            return;
        }

        LavalinkTrack? track = _musicStreaming.NowPlaying(stream.Guild.UniqueId);
        TimeSpan? trackPosition = _musicStreaming.GetCurrentPosition(stream.Guild.UniqueId);
        if (track is null)
        {
            // Fail-fast: If there's no message to delete, we can skip directly to the end.
            if (stream.NowPlayingEmbedMessageId is <= 0)
                return;

            DiscordMessage? messageToDelete = null;
            try
            {
                messageToDelete = await channel.GetMessageAsync(stream.NowPlayingEmbedMessageId);
            }
            catch (NotFoundException)
            {
                _logger.MessageNotFound(stream.NowPlayingEmbedMessageId, stream.NowPlayingEmbedChannelId, stream.Guild.UniqueId);
            }

            if (messageToDelete is not null)
                await messageToDelete.DeleteAsync();

            // The message is gone, so a stop does not come between that and the record.
            await _dbActions.UpdateMusicStreamingAsync(stream.Guild.UniqueId, nowPlayingEmbedMessageId: 0, cancellationToken: CancellationToken.None);

            return;
        }

        DiscordEmbed embed = MusicStreamingEmbeds.BuildMusicStreamingNowPlayingEmbed(track, trackPosition);
        if (stream.NowPlayingEmbedMessageId is > 0)
        {
            DiscordMessage? messageToEdit = null;
            try
            {
                messageToEdit = await channel.GetMessageAsync(stream.NowPlayingEmbedMessageId);
            }
            catch (NotFoundException)
            {
                _logger.MessageNotFound(stream.NowPlayingEmbedMessageId, stream.NowPlayingEmbedChannelId, stream.Guild.UniqueId);
            }

            if (messageToEdit is not null)
            {
                await messageToEdit.ModifyAsync(embed: embed);
                return;
            }
        }

        // This should only be reached if the message does not exist.
        DiscordMessage? sentMessage = await channel.SendMessageAsync(embed: embed);
        // Without the record the message is posted a second time, so a stop does not come between the two.
        await _dbActions.UpdateMusicStreamingAsync(stream.Guild.UniqueId, nowPlayingEmbedMessageId: sentMessage.Id, cancellationToken: CancellationToken.None);
    }
}
