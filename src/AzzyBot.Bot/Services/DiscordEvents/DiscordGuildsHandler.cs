using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging;
using AzzyBot.Bot.Services.Interfaces;
using AzzyBot.Bot.Settings;
using AzzyBot.Bot.Utilities;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.Interfaces;

using DSharpPlus;
using DSharpPlus.Entities;
using DSharpPlus.EventArgs;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Services.DiscordEvents;

public sealed class DiscordGuildsHandler(ILogger<DiscordGuildsHandler> logger, IOptions<AzzyBotSettings> settings, ICronJobManager cron, IDbActions dbActions, IDiscordBotService botService)
    : IEventHandler<GuildCreatedEventArgs>, IEventHandler<GuildDeletedEventArgs>, IEventHandler<GuildDownloadCompletedEventArgs>
{
    private readonly ILogger<DiscordGuildsHandler> _logger = logger;
    private readonly AzzyBotSettings _settings = settings.Value;
    private readonly ICronJobManager _cron = cron;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;

    public async Task HandleEventAsync(DiscordClient sender, GuildCreatedEventArgs eventArgs)
    {
        ArgumentNullException.ThrowIfNull(eventArgs);

        _logger.GuildCreated(eventArgs.Guild.Name);

        await _dbActions.CreateGuildAsync(eventArgs.Guild.Id);
        await GuildCreatedHelperAsync([eventArgs.Guild]);
    }

    public async Task HandleEventAsync(DiscordClient sender, GuildDeletedEventArgs eventArgs)
    {
        ArgumentNullException.ThrowIfNull(eventArgs);

        if (eventArgs.Guild.Id == _settings.ServerId)
        {
            _logger.RemovedFromHomeGuild(_settings.ServerId);
            Environment.Exit(0);

            return;
        }
        else if (eventArgs.Unavailable)
        {
            _logger.GuildUnavailable(eventArgs.Guild.Name);
            return;
        }

        _logger.GuildDeleted(eventArgs.Guild.Name);

        await _dbActions.DeleteGuildAsync(eventArgs.Guild.Id);

        DiscordEmbed embed = EmbedBuilder.BuildGuildRemovedEmbed(eventArgs.Guild.Id, eventArgs.Guild);
        await _botService.SendMessageAsync(_settings.NotificationChannelId, embeds: [embed]);
    }

    public async Task HandleEventAsync(DiscordClient sender, GuildDownloadCompletedEventArgs eventArgs)
    {
        ArgumentNullException.ThrowIfNull(eventArgs);

        if (!eventArgs.Guilds.ContainsKey(_settings.ServerId))
        {
            _logger.NotInHomeGuild(_settings.ServerId);
            Environment.Exit(0);

            return;
        }

        IEnumerable<DiscordGuild> addedGuilds = await _dbActions.CreateGuildsAsync(eventArgs.Guilds);
        if (addedGuilds.Any())
            await GuildCreatedHelperAsync(addedGuilds);

        DiscordEmbed embed;
        IEnumerable<ulong> removedGuilds = await _dbActions.DeleteGuildsAsync(eventArgs.Guilds.Values.ToAsyncEnumerable());
        if (removedGuilds.Any())
        {
            foreach (ulong removedGuild in removedGuilds)
            {
                embed = EmbedBuilder.BuildGuildRemovedEmbed(removedGuild);
                await _botService.SendMessageAsync(_settings.NotificationChannelId, embeds: [embed]);
            }
        }

        IReadOnlyList<GuildEntity> guilds = await _dbActions.ReadGuildsAsync(loadEverything: true);
        await _botService.CheckPermissionsAsync(guilds);

        AzzyBotEntity? azzy = await _dbActions.ReadAzzyBotAsync();
#if DEBUG || DOCKER_DEBUG
        if (azzy is null)
#else
        if (azzy is null || azzy.LastGuildReminderCheck.AddDays(0.98) > DateTimeOffset.UtcNow)
#endif
            return;

        // Start the Guild Reminder Check
        _cron.RunAzzyBotInactiveGuildJob();
        azzy.LastGuildReminderCheck = DateTimeOffset.UtcNow;
        await _dbActions.UpdateAzzyBotAsync(updateLastGuildReminder: true);
    }

    private async Task GuildCreatedHelperAsync(IEnumerable<DiscordGuild> guilds)
    {
        DiscordChannel? channel;
        DiscordEmbed embed = EmbedBuilder.BuildAzzyAddedEmbed();
        DiscordMember owner;
        foreach (DiscordGuild guild in guilds)
        {
            owner = await guild.GetGuildOwnerAsync();
            await owner.SendMessageAsync(embed);

            channel = guild.GetDefaultChannel();
            if (channel is not null)
            {
                await channel.SendMessageAsync(embed);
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
