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

        await RunStepAsync(async () => await _dbActions.CreateGuildAsync(eventArgs.Guild.Id, CancellationToken.None));
        await WelcomeGuildAsync(eventArgs.Guild);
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

        await RunStepAsync(async () => await _dbActions.DeleteGuildAsync(eventArgs.Guild.Id, CancellationToken.None));
        await RunStepAsync(async () => await ReportRemovedGuildAsync(eventArgs.Guild.Id, eventArgs.Guild));
    }

    private async Task HandleEventCoreAsync(GuildDownloadCompletedEventArgs eventArgs)
    {
        if (!eventArgs.Guilds.ContainsKey(_settings.ServerId))
        {
            _logger.NotInHomeGuild(_settings.ServerId);
            _lifetime.StopApplication();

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
        catch (Exception exception) when (exception is not OperationCanceledException || !_lifetime.ApplicationStopping.IsCancellationRequested)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }

    private async Task AddNewGuildsAsync(IReadOnlyDictionary<ulong, DiscordGuild> guilds)
    {
        foreach (DiscordGuild guild in await _dbActions.CreateGuildsAsync(guilds, CancellationToken.None))
        {
            await WelcomeGuildAsync(guild);
        }
    }

    private async Task RemoveLeftGuildsAsync(IReadOnlyDictionary<ulong, DiscordGuild> guilds)
    {
        foreach (ulong removedGuild in await _dbActions.DeleteGuildsAsync(guilds.Values.ToAsyncEnumerable(), CancellationToken.None))
        {
            await RunStepAsync(async () => await ReportRemovedGuildAsync(removedGuild));
        }
    }

    private async Task CheckPermissionsAsync()
    {
        IReadOnlyList<GuildEntity> guilds = await _dbActions.ReadGuildsAsync(GuildIncludes.Everything, CancellationToken.None);
        await _botService.CheckPermissionsAsync(guilds, CancellationToken.None);
    }

    /// <summary>
    /// Starts the job that reminds the servers without settings, which also stores when it ran.
    /// </summary>
    private async Task StartReminderAsync()
    {
        AzzyBotEntity? azzyBot = await _dbActions.ReadAzzyBotAsync(CancellationToken.None);
#if DEBUG
        if (azzyBot is null)
#else
        if (azzyBot is null || azzyBot.LastGuildReminderCheck.AddDays(0.98) > _timeProvider.GetUtcNow())
#endif
            return;

        _cron.RunAzzyBotInactiveGuildJob();
    }

    private async Task ReportRemovedGuildAsync(ulong guildId, DiscordGuild? guild = null)
    {
        DiscordEmbed embed = GuildEmbeds.BuildGuildRemovedEmbed(guildId, _timeProvider.GetLocalNow(), guild);
        await _botService.SendMessageAsync(_settings.NotificationChannelId, embeds: [embed]);
    }

    private async Task WelcomeGuildAsync(DiscordGuild guild)
    {
        DiscordEmbed welcomeEmbed = GuildEmbeds.BuildAzzyAddedEmbed();
        await RunStepAsync(async () => await WelcomeOwnerAsync(guild, welcomeEmbed));
        await RunStepAsync(async () => await WelcomeMembersAsync(guild, welcomeEmbed));
        await RunStepAsync(async () => await ReportAddedGuildAsync(guild));
    }

    private static async Task WelcomeOwnerAsync(DiscordGuild guild, DiscordEmbed welcomeEmbed)
    {
        DiscordMember owner = await guild.GetGuildOwnerAsync();
        await owner.SendMessageAsync(welcomeEmbed);
    }

    private async Task WelcomeMembersAsync(DiscordGuild guild, DiscordEmbed welcomeEmbed)
    {
        DiscordChannel? channel = guild.GetDefaultChannel();
        if (channel is null)
        {
            _logger.UnableToNotifyGuildCreated(guild.Id);
            return;
        }

        await channel.SendMessageAsync(welcomeEmbed);
    }

    private async Task ReportAddedGuildAsync(DiscordGuild guild)
    {
        DiscordEmbed addedEmbed = await GuildEmbeds.BuildGuildAddedEmbedAsync(guild);
        await _botService.SendMessageAsync(_settings.NotificationChannelId, embeds: [addedEmbed]);
    }
}
