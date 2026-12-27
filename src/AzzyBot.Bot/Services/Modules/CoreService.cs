using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

using AzzyBot.Bot.Helpers;
using AzzyBot.Bot.Logging;
using AzzyBot.Bot.Services.Interfaces;
using AzzyBot.Bot.Services.Modules.Interfaces;
using AzzyBot.Bot.Settings;
using AzzyBot.Bot.Structs;
using AzzyBot.Bot.Utilities;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.Interfaces;

using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Services.Modules;

public sealed class CoreService(ILogger<CoreService> logger, IOptions<AzzyBotSettings> settings, IDbActions dbActions, IDiscordBotService botService) : ICoreService
{
    private readonly ILogger<CoreService> _logger = logger;
    private readonly AzzyBotSettings _settings = settings.Value;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;

    public async Task<IReadOnlyDictionary<GuildEntity, AzzyInactiveGuildStruct>> CheckUnusedGuildsAsync()
    {
        IReadOnlyList<GuildEntity> guilds = await _dbActions.ReadGuildsAsync(loadGuildPrefs: true);
        if (guilds.Count is 0)
            return new Dictionary<GuildEntity, AzzyInactiveGuildStruct>();

        HashSet<GuildEntity> noLegals = [.. guilds.Where(g => !g.LegalsAccepted && g.UniqueId != _settings.ServerId)];
        HashSet<GuildEntity> noConfig = [.. guilds.Where(g => !g.ConfigSet && g.UniqueId != _settings.ServerId)];
        HashSet<GuildEntity> allCombined = [.. noConfig.Union(noLegals)];

        Dictionary<GuildEntity, AzzyInactiveGuildStruct> victims = [];
        foreach (GuildEntity guild in allCombined)
        {
            DiscordGuild? dGuild = _botService.GetDiscordGuild(guild.UniqueId);
            if (dGuild is null)
                continue;

            AzzyInactiveGuildStruct guildStruct = new()
            {
                Guild = dGuild,
                NoConfig = noConfig.Contains(guild),
                NoLegals = noLegals.Contains(guild)
            };

            victims.Add(guild, guildStruct);
        }

        await _dbActions.UpdateAzzyBotAsync(updateLastGuildReminder: true);

        return victims;
    }

    public async Task<int> DeleteUnusedGuildsAsync(IReadOnlyDictionary<GuildEntity, AzzyInactiveGuildStruct> guilds)
    {
        ArgumentNullException.ThrowIfNull(guilds);
        ArgumentOutOfRangeException.ThrowIfLessThan(guilds.Count, 1);

        StringBuilder sb = new();
        int count = 0;
        foreach (KeyValuePair<GuildEntity, AzzyInactiveGuildStruct> guild in guilds)
        {
            sb.AppendLine(GeneralStrings.ReminderForceLeaveAnnouncement);
            if (guild.Value.NoLegals)
                sb.AppendLine(GeneralStrings.ReminderLegals);

            if (guild.Value.NoConfig)
                sb.AppendLine(GeneralStrings.ReminderConfig);

            sb.AppendLine(GeneralStrings.ReminderForceLeaveEnd);

            bool result = false;
            if (guild.Key.Preferences.AdminNotifyChannelId is not 0)
            {
                result = await _botService.SendMessageAsync(guild.Key.Preferences.AdminNotifyChannelId, content: sb.ToString());
                _logger.BackgroundServiceGuildDeletionNotified(guild.Key.Preferences.AdminNotifyChannelId, guild.Key.UniqueId);
            }

            if (!result)
            {
                result = await _botService.SendMessageToOwnerAsync(guild.Key.UniqueId, content: sb.ToString());
                _logger.BackgroundServiceGuildDeletionNotifiedOwner(guild.Key.UniqueId);
            }

            if (!result)
            {
                _logger.UnableToNotifyUnusedGuildDeleted(guild.Value.Guild.Name, guild.Key.UniqueId);
                continue;
            }

            await guild.Value.Guild.LeaveAsync();
            sb.Clear();
            count++;
        }

        return count;
    }

    [SuppressMessage("Style", "IDE0045:Convert to conditional expression", Justification = "We do not nest ternary expressions.")]
    public async Task<int> NotifyUnusedGuildsAsync(IReadOnlyDictionary<GuildEntity, AzzyInactiveGuildStruct> guilds)
    {
        ArgumentNullException.ThrowIfNull(guilds);
        ArgumentOutOfRangeException.ThrowIfLessThan(guilds.Count, 1);

        int count = 0;
        foreach (KeyValuePair<GuildEntity, AzzyInactiveGuildStruct> guild in guilds)
        {
            DateTimeOffset leaveDate;
            if (guild.Key.ReminderLeaveDate != DateTimeOffset.MinValue)
            {
                leaveDate = guild.Key.ReminderLeaveDate;
            }
            else
            {
                leaveDate = (guild.Value.NoLegals)
                    ? DateTimeOffset.UtcNow.AddDays(3)
                    : DateTimeOffset.UtcNow.AddDays(7);
            }

            DiscordEmbed embed = EmbedBuilder.BuildAzzyInactiveGuildEmbed(guild.Value.NoConfig, guild.Value.NoLegals, guild.Value.Guild, in leaveDate);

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

            await _dbActions.UpdateGuildAsync(guild.Key.UniqueId, reminderLeaveDate: leaveDate);
            count++;
        }

        return count;
    }
}
