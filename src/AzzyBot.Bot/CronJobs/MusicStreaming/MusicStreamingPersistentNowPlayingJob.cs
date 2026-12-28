using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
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

public sealed class MusicStreamingPersistentNowPlayingJob(ILogger<MusicStreamingPersistentNowPlayingJob> logger, IMusicStreamingService musicStreaming, IDbActions dbActions, IDiscordBotService botService, TimeProvider timeProvider) : IJob
{
    private readonly ILogger<MusicStreamingPersistentNowPlayingJob> _logger = logger;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly IMusicStreamingService _musicStreaming = musicStreaming;
    private readonly TimeProvider _timeProvider = timeProvider;

    [SuppressMessage("Style", "RUL0013:A catch names the exceptions that it handles", Justification = "A job is the top of its operation, so nobody further up can still report the failure (2026-12-28).")]
    public async Task RunAsync(IJobExecutionContext context, CancellationToken token)
    {
        try
        {
            IReadOnlyList<MusicStreamingEntity> musicStreams = await _dbActions.ReadMusicStreamingAsync(loadGuild: true);
            if (musicStreams.Count is 0)
                return;

            foreach (MusicStreamingEntity stream in musicStreams)
            {
                token.ThrowIfCancellationRequested();
                await UpdateNowPlayingEmbedAsync(stream);
            }
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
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

            await _dbActions.UpdateMusicStreamingAsync(stream.Guild.UniqueId, nowPlayingEmbedMessageId: 0);

            return;
        }

        DiscordEmbed embed = EmbedBuilder.BuildMusicStreamingNowPlayingEmbed(track, trackPosition);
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
        await _dbActions.UpdateMusicStreamingAsync(stream.Guild.UniqueId, nowPlayingEmbedMessageId: sentMessage.Id);
    }
}
