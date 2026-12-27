using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Settings;
using AzzyBot.Bot.Structs.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Models.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Services.General;

public sealed class CoreService(ILogger<CoreService> logger, IOptions<AzzyBotSettings> settings, IDbActions dbActions, IDiscordBotService botService, TimeProvider timeProvider) : ICoreService
{
    private readonly ILogger<CoreService> _logger = logger;
    private readonly AzzyBotSettings _settings = settings.Value;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    public async Task<IReadOnlyDictionary<GuildEntity, AzzyInactiveGuild>> CheckUnusedGuildsAsync()
    {
        IReadOnlyList<GuildEntity> guilds = await _dbActions.ReadGuildsAsync(GuildIncludes.Preferences);
        if (guilds.Count is 0)
            return new Dictionary<GuildEntity, AzzyInactiveGuild>();

        HashSet<GuildEntity> guildsWithoutLegals = [.. guilds.Where(g => !g.LegalsAccepted && g.UniqueId != _settings.ServerId)];
        HashSet<GuildEntity> guildsWithoutConfig = [.. guilds.Where(g => !g.ConfigSet && g.UniqueId != _settings.ServerId)];
        HashSet<GuildEntity> allCombined = [.. guildsWithoutConfig.Union(guildsWithoutLegals)];

        Dictionary<GuildEntity, AzzyInactiveGuild> victims = [];
        foreach (GuildEntity guild in allCombined)
        {
            DiscordGuild? discordGuild = _botService.GetDiscordGuild(guild.UniqueId);
            if (discordGuild is null)
                continue;

            AzzyInactiveGuild inactiveGuild = new()
            {
                Guild = discordGuild,
                HasConfig = !guildsWithoutConfig.Contains(guild),
                HasAcceptedLegals = !guildsWithoutLegals.Contains(guild)
            };

            victims.Add(guild, inactiveGuild);
        }

        await _dbActions.UpdateAzzyBotLastGuildReminderCheckAsync();

        return victims;
    }

    public Task<int> DeleteUnusedGuildsAsync(IReadOnlyDictionary<GuildEntity, AzzyInactiveGuild> guilds)
    {
        ArgumentNullException.ThrowIfNull(guilds);
        ArgumentOutOfRangeException.ThrowIfLessThan(guilds.Count, 1, nameof(guilds));

        return DeleteUnusedGuildsCoreAsync(guilds);
    }

    private async Task<int> DeleteUnusedGuildsCoreAsync(IReadOnlyDictionary<GuildEntity, AzzyInactiveGuild> guilds)
    {
        StringBuilder builder = new();
        int count = 0;
        foreach (KeyValuePair<GuildEntity, AzzyInactiveGuild> guild in guilds)
        {
            builder.AppendLine(GeneralTextConstants.ReminderForceLeaveAnnouncement);
            if (!guild.Value.HasAcceptedLegals)
                builder.AppendLine(GeneralTextConstants.ReminderLegals);

            if (!guild.Value.HasConfig)
                builder.AppendLine(GeneralTextConstants.ReminderConfig);

            builder.AppendLine(GeneralTextConstants.ReminderForceLeaveEnd);

            bool result = false;
            if (guild.Key.Preferences.AdminNotifyChannelId is not 0)
            {
                result = await _botService.SendMessageAsync(guild.Key.Preferences.AdminNotifyChannelId, content: builder.ToString());
                _logger.BackgroundServiceGuildDeletionNotified(guild.Key.Preferences.AdminNotifyChannelId, guild.Key.UniqueId);
            }

            if (!result)
            {
                result = await _botService.SendMessageToOwnerAsync(guild.Key.UniqueId, content: builder.ToString());
                _logger.BackgroundServiceGuildDeletionNotifiedOwner(guild.Key.UniqueId);
            }

            if (!result)
            {
                _logger.UnableToNotifyUnusedGuildDeleted(guild.Value.Guild.Name, guild.Key.UniqueId);
                continue;
            }

            await guild.Value.Guild.LeaveAsync();
            builder.Clear();
            count++;
        }

        return count;
    }

    public Task<int> NotifyUnusedGuildsAsync(IReadOnlyDictionary<GuildEntity, AzzyInactiveGuild> guilds)
    {
        ArgumentNullException.ThrowIfNull(guilds);
        ArgumentOutOfRangeException.ThrowIfLessThan(guilds.Count, 1, nameof(guilds));

        return NotifyUnusedGuildsCoreAsync(guilds);
    }

    [SuppressMessage("Style", "IDE0045:Convert to conditional expression", Justification = "We do not nest ternary expressions.")]
    private async Task<int> NotifyUnusedGuildsCoreAsync(IReadOnlyDictionary<GuildEntity, AzzyInactiveGuild> guilds)
    {
        int count = 0;
        foreach (KeyValuePair<GuildEntity, AzzyInactiveGuild> guild in guilds)
        {
            DateTimeOffset leaveDate;
            if (guild.Key.ReminderLeaveDate != DateTimeOffset.MinValue)
            {
                leaveDate = guild.Key.ReminderLeaveDate;
            }
            else
            {
                leaveDate = (guild.Value.HasAcceptedLegals)
                    ? _timeProvider.GetUtcNow().AddDays(7)
                    : _timeProvider.GetUtcNow().AddDays(3);
            }

            DiscordEmbed embed = EmbedBuilder.BuildAzzyInactiveGuildEmbed(guild.Value, in leaveDate, _timeProvider.GetUtcNow());

            bool result = false;
            if (guild.Key.Preferences.AdminNotifyChannelId is not 0)
            {
                result = await _botService.SendMessageAsync(guild.Key.Preferences.AdminNotifyChannelId, embeds: [embed]);
                _logger.BackgroundServiceGuildUnusedNotified(guild.Key.Preferences.AdminNotifyChannelId, guild.Key.UniqueId);
            }

            if (!result)
            {
                result = await _botService.SendMessageToOwnerAsync(guild.Key.UniqueId, embeds: [embed]);
                _logger.BackgroundServiceGuildUnusedNotifiedOwner(guild.Key.UniqueId);
            }

            if (!result)
            {
                _logger.UnableToNotifyUnusedGuildUnused(guild.Value.Guild.Name, guild.Key.UniqueId);
                continue;
            }

            GuildUpdate guildUpdate = new() { ReminderLeaveDate = leaveDate };
            await _dbActions.UpdateGuildAsync(guild.Key.UniqueId, guildUpdate);
            count++;
        }

        return count;
    }
}
