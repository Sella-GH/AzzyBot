using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Settings;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using DSharpPlus;
using DSharpPlus.Entities;
using DSharpPlus.EventArgs;

using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// Handles the servers that the bot joins, leaves and finds at its start.
/// </summary>
/// <remarks>
/// The only tokens in reach are those of the lifetime of the host, and an event is not stopped half-way, so no call gets one.
/// </remarks>
internal sealed class DiscordGuildsHandler(ILogger<DiscordGuildsHandler> logger, IOptions<AzzyBotSettings> settings, ICronJobManager cron, IDbActions dbActions, IDiscordBotService botService, IHostApplicationLifetime lifetime, TimeProvider timeProvider)
    : IEventHandler<GuildCreatedEventArgs>, IEventHandler<GuildDeletedEventArgs>, IEventHandler<GuildDownloadCompletedEventArgs>
{
    private readonly ILogger<DiscordGuildsHandler> _logger = logger;
    private readonly AzzyBotSettings _settings = settings.Value;
    private readonly ICronJobManager _cron = cron;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly IHostApplicationLifetime _lifetime = lifetime;
    private readonly TimeProvider _timeProvider = timeProvider;

    public Task HandleEventAsync(DiscordClient sender, GuildCreatedEventArgs eventArgs)
    {
        ArgumentNullException.ThrowIfNull(eventArgs);

        return HandleEventCoreAsync(eventArgs);
    }

    public Task HandleEventAsync(DiscordClient sender, GuildDeletedEventArgs eventArgs)
    {
        ArgumentNullException.ThrowIfNull(eventArgs);

        return HandleEventCoreAsync(eventArgs);
    }

    public Task HandleEventAsync(DiscordClient sender, GuildDownloadCompletedEventArgs eventArgs)
    {
        ArgumentNullException.ThrowIfNull(eventArgs);

        return HandleEventCoreAsync(eventArgs);
    }

    private async Task HandleEventCoreAsync(GuildCreatedEventArgs eventArgs)
    {
        _logger.GuildCreated(eventArgs.Guild.Name);

        await _dbActions.CreateGuildAsync(eventArgs.Guild.Id, CancellationToken.None);
        await GuildCreatedHelperAsync([eventArgs.Guild]);
    }

    private async Task HandleEventCoreAsync(GuildDeletedEventArgs eventArgs)
    {
        if (eventArgs.Guild.Id == _settings.ServerId)
        {
            _logger.RemovedFromHomeGuild(_settings.ServerId);
            _lifetime.StopApplication();

            return;
        }

        if (eventArgs.Unavailable)
        {
            _logger.GuildUnavailable(eventArgs.Guild.Name);
            return;
        }

        _logger.GuildDeleted(eventArgs.Guild.Name);

        await _dbActions.DeleteGuildAsync(eventArgs.Guild.Id, CancellationToken.None);

        DiscordEmbed embed = EmbedBuilder.BuildGuildRemovedEmbed(eventArgs.Guild.Id, _timeProvider.GetLocalNow(), eventArgs.Guild);
        await _botService.SendMessageAsync(_settings.NotificationChannelId, embeds: [embed]);
    }

    private async Task HandleEventCoreAsync(GuildDownloadCompletedEventArgs eventArgs)
    {
        if (!eventArgs.Guilds.ContainsKey(_settings.ServerId))
        {
            _logger.NotInHomeGuild(_settings.ServerId);
            _lifetime.StopApplication();

            return;
        }

        IEnumerable<DiscordGuild> addedGuilds = await _dbActions.CreateGuildsAsync(eventArgs.Guilds, CancellationToken.None);
        if (addedGuilds.Any())
            await GuildCreatedHelperAsync(addedGuilds);

        DiscordEmbed embed;
        IEnumerable<ulong> removedGuilds = await _dbActions.DeleteGuildsAsync(eventArgs.Guilds.Values.ToAsyncEnumerable(), CancellationToken.None);
        if (removedGuilds.Any())
        {
            foreach (ulong removedGuild in removedGuilds)
            {
                embed = EmbedBuilder.BuildGuildRemovedEmbed(removedGuild, _timeProvider.GetLocalNow());
                await _botService.SendMessageAsync(_settings.NotificationChannelId, embeds: [embed]);
            }
        }

        IReadOnlyList<GuildEntity> guilds = await _dbActions.ReadGuildsAsync(GuildIncludes.Everything, CancellationToken.None);
        await _botService.CheckPermissionsAsync(guilds, CancellationToken.None);

        AzzyBotEntity? azzyBot = await _dbActions.ReadAzzyBotAsync(CancellationToken.None);
#if DEBUG
        if (azzyBot is null)
#else
        if (azzyBot is null || azzyBot.LastGuildReminderCheck.AddDays(0.98) > _timeProvider.GetUtcNow())
#endif
            return;

        _cron.RunAzzyBotInactiveGuildJob();
        azzyBot.LastGuildReminderCheck = _timeProvider.GetUtcNow();
        await _dbActions.UpdateAzzyBotLastGuildReminderCheckAsync(CancellationToken.None);
    }

    private async Task GuildCreatedHelperAsync(IEnumerable<DiscordGuild> guilds)
    {
        DiscordChannel? channel;
        DiscordEmbed welcomeEmbed = EmbedBuilder.BuildAzzyAddedEmbed();
        DiscordMember owner;
        foreach (DiscordGuild guild in guilds)
        {
            owner = await guild.GetGuildOwnerAsync();
            await owner.SendMessageAsync(welcomeEmbed);

            channel = guild.GetDefaultChannel();
            if (channel is not null)
            {
                await channel.SendMessageAsync(welcomeEmbed);
            }
            else
            {
                _logger.UnableToNotifyGuildCreated(guild.Id);
            }

            DiscordEmbed addedEmbed = await EmbedBuilder.BuildGuildAddedEmbedAsync(guild);
            await _botService.SendMessageAsync(_settings.NotificationChannelId, embeds: [addedEmbed]);
        }
    }
}
