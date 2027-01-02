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

        await RunStepAsync(async () => await _dbActions.CreateGuildAsync(eventArgs.Guild.Id));
        await WelcomeGuildAsync(eventArgs.Guild);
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

        await RunStepAsync(async () => await _dbActions.DeleteGuildAsync(eventArgs.Guild.Id));
        await RunStepAsync(async () => await ReportRemovedGuildAsync(eventArgs.Guild.Id, eventArgs.Guild));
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

        await RunStepAsync(async () => await AddNewGuildsAsync(eventArgs.Guilds));
        await RunStepAsync(async () => await RemoveLeftGuildsAsync(eventArgs.Guilds));
        await RunStepAsync(CheckPermissionsAsync);
        await RunStepAsync(StartReminderAsync);
    }

    /// <summary>
    /// Reports an error of one step to the error channel, so that the steps after it still run.
    /// </summary>
    private async Task RunStepAsync(Func<Task> step)
    {
        try
        {
            await step();
        }
        catch (Exception ex) when (ex is not OperationCanceledException or TaskCanceledException)
        {
            await _botService.LogExceptionAsync(ex, DateTimeOffset.Now);
        }
    }

    private async Task AddNewGuildsAsync(IReadOnlyDictionary<ulong, DiscordGuild> guilds)
    {
        foreach (DiscordGuild guild in await _dbActions.CreateGuildsAsync(guilds))
        {
            await WelcomeGuildAsync(guild);
        }
    }

    private async Task RemoveLeftGuildsAsync(IReadOnlyDictionary<ulong, DiscordGuild> guilds)
    {
        foreach (ulong removedGuild in await _dbActions.DeleteGuildsAsync(guilds.Values.ToAsyncEnumerable()))
        {
            await RunStepAsync(async () => await ReportRemovedGuildAsync(removedGuild));
        }
    }

    private async Task CheckPermissionsAsync()
    {
        IReadOnlyList<GuildEntity> guilds = await _dbActions.ReadGuildsAsync(loadEverything: true);
        await _botService.CheckPermissionsAsync(guilds);
    }

    private async Task StartReminderAsync()
    {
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

    private async Task ReportRemovedGuildAsync(ulong guildId, DiscordGuild? guild = null)
    {
        DiscordEmbed embed = EmbedBuilder.BuildGuildRemovedEmbed(guildId, guild);
        await _botService.SendMessageAsync(_settings.NotificationChannelId, embeds: [embed]);
    }

    private async Task WelcomeGuildAsync(DiscordGuild guild)
    {
        DiscordEmbed embed = EmbedBuilder.BuildAzzyAddedEmbed();
        await RunStepAsync(async () => await WelcomeOwnerAsync(guild, embed));
        await RunStepAsync(async () => await WelcomeMembersAsync(guild, embed));
        await RunStepAsync(async () => await ReportAddedGuildAsync(guild));
    }

    private static async Task WelcomeOwnerAsync(DiscordGuild guild, DiscordEmbed embed)
    {
        DiscordMember owner = await guild.GetGuildOwnerAsync();
        await owner.SendMessageAsync(embed);
    }

    private async Task WelcomeMembersAsync(DiscordGuild guild, DiscordEmbed embed)
    {
        DiscordChannel? channel = guild.GetDefaultChannel();
        if (channel is null)
        {
            _logger.UnableToNotifyGuildCreated(guild.Id);
            return;
        }

        await channel.SendMessageAsync(embed);
    }

    private async Task ReportAddedGuildAsync(DiscordGuild guild)
    {
        DiscordEmbed addedEmbed = await EmbedBuilder.BuildGuildAddedEmbedAsync(guild);
        await _botService.SendMessageAsync(_settings.NotificationChannelId, embeds: [addedEmbed]);
    }
}
