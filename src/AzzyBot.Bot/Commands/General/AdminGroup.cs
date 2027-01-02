using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

using AzzyBot.Bot.Autocompletes.General;
using AzzyBot.Bot.Choices.Discord;
using AzzyBot.Bot.Choices.General;
using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Settings;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ArgumentModifiers;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Commands.General;

[Command("admin")]
[RequireGuild]
[RequireApplicationOwner]
[RequirePermissions(botPermissions: [], userPermissions: [DiscordPermission.Administrator])]
internal sealed class AdminGroup(ILogger<AdminGroup> logger, IOptions<AzzyBotSettings> settings, IDbActions dbActions, IDiscordBotService botService, IHostEnvironment environment, TimeProvider timeProvider)
{
    private readonly ILogger<AdminGroup> _logger = logger;
    private readonly AzzyBotSettings _settings = settings.Value;
    private readonly IDbActions _dbActions = dbActions;
    private readonly string _logsDirectory = Path.GetFullPath("Logs", environment.ContentRootPath);
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    [Command("change-bot-status")]
    [Description("Change the global bot status according to your likes.")]
    public ValueTask ChangeStatusAsync
    (
        SlashCommandContext context,
        [Description("Choose the activity type which the bot should have.")][SlashChoiceProvider<BotActivityProvider>] int activity,
        [Description("Choose the status type which the bot should have.")][SlashChoiceProvider<BotStatusProvider>] int status,
        [Description("Enter a custom doing which is added after the activity type.")][MinMaxLength(0, 128)] string doing,
        [Description("Enter a custom url. Only usable when having activity type streaming or watching!")] Uri? url = null,
        [Description("Reset the bot status to default.")][SlashChoiceProvider<BooleanYesNoStateProvider>] int reset = 0
    )
    {
        ArgumentNullException.ThrowIfNull(context);

        return ChangeStatusCoreAsync(context, activity, status, doing, url, reset);
    }

    private async ValueTask ChangeStatusCoreAsync(SlashCommandContext context, int activity, int status, string doing, Uri? url, int reset)
    {
        _logger.CommandRequested(nameof(ChangeStatusAsync), context.User.Username);

        await context.DeferResponseAsync();

        await _botService.SetBotStatusAsync(status, activity, doing, url, reset is 1);

        if (reset is 1)
        {
            await context.EditResponseAsync(GeneralTextConstants.BotStatusReset);
        }
        else
        {
            await context.EditResponseAsync(GeneralTextConstants.BotStatusChanged);
        }
    }

    [Command("get-joined-server")]
    [Description("Displays all servers the bot is in.")]
    public ValueTask GetJoinedGuildsAsync
    (
        SlashCommandContext context,
        [Description("Select the server you want to get more information about.")][SlashAutoCompleteProvider<GuildsAutocomplete>] string? serverId = null
    )
    {
        ArgumentNullException.ThrowIfNull(context);

        return GetJoinedGuildsCoreAsync(context, serverId);
    }

    private async ValueTask GetJoinedGuildsCoreAsync(SlashCommandContext context, string? serverId)
    {
        _logger.CommandRequested(nameof(GetJoinedGuildsAsync), context.User.Username);

        await context.DeferResponseAsync();

        IReadOnlyDictionary<ulong, DiscordGuild> guilds = _botService.GetDiscordGuilds;
        if (guilds.Count is 0)
        {
            await context.EditResponseAsync(GeneralTextConstants.NoGuildFound);
            return;
        }

        if (string.IsNullOrWhiteSpace(serverId))
        {
            // If no server id is provided, show all servers the bot is in.
            const string TooManyServers = "... and more!";
            StringBuilder stringBuilder = new();
            stringBuilder.AppendLine("I am in the following servers:");
            foreach (DiscordGuild guild in guilds.Values)
            {
                if (stringBuilder.Length + TooManyServers.Length is > 2000)
                {
                    stringBuilder.AppendLine(TooManyServers);
                    break;
                }

                stringBuilder.AppendLine(CultureConstants.UserText, $"- {guild.Name} ({guild.Id})");
            }

            await context.EditResponseAsync(stringBuilder.ToString());
        }
        else if (!ulong.TryParse(serverId, out ulong guildIdValue))
        {
            await context.EditResponseAsync(GeneralTextConstants.GuildIdInvalid);
        }
        else if (guildIdValue is not 0)
        {
            if (!guilds.TryGetValue(guildIdValue, out DiscordGuild? guild))
            {
                _logger.DiscordItemNotFound(nameof(DiscordGuild), guildIdValue);
                await context.EditResponseAsync(GeneralTextConstants.GuildNotFound);
                return;
            }

            DiscordEmbed embed = await GuildEmbeds.BuildGuildAddedEmbedAsync(guild, getInfo: true);
            await context.EditResponseAsync(embed);
        }
    }

    [Command("remove-joined-server")]
    [Description("Removes the bot from a server.")]
    public ValueTask RemoveJoinedGuildAsync
    (
        SlashCommandContext context,
        [Description("Select the server you want to remove.")][SlashAutoCompleteProvider<GuildsAutocomplete>] string serverId
    )
    {
        ArgumentNullException.ThrowIfNull(context);

        return RemoveJoinedGuildCoreAsync(context, serverId);
    }

    private async ValueTask RemoveJoinedGuildCoreAsync(SlashCommandContext context, string serverId)
    {
        _logger.CommandRequested(nameof(RemoveJoinedGuildAsync), context.User.Username);

        if (!ulong.TryParse(serverId, out ulong guildIdValue))
        {
            await context.RespondAsync(GeneralTextConstants.GuildIdInvalid, ephemeral: true);
            return;
        }

        await context.DeferResponseAsync();

        DiscordGuild? guild = _botService.GetDiscordGuild(guildIdValue);
        if (guild is null)
        {
            _logger.DiscordItemNotFound(nameof(DiscordGuild), guildIdValue);
            await context.EditResponseAsync(GeneralTextConstants.GuildNotFound);
            return;
        }

        if (guild.Id == _settings.ServerId)
        {
            await context.EditResponseAsync(GeneralTextConstants.CanNotLeaveServer);
            return;
        }

        await guild.LeaveAsync();

        await context.EditResponseAsync($"I left **{guild.Name}** ({guild.Id}).");
    }

    [Command("reset-legals")]
    [Description("Resets the legals for all guilds where the bot is in.")]
    public ValueTask ResetLegalsAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        return ResetLegalsCoreAsync(context);
    }

    private async ValueTask ResetLegalsCoreAsync(SlashCommandContext context)
    {
        _logger.CommandRequested(nameof(ResetLegalsAsync), context.User.Username);

        await context.DeferResponseAsync();

        await _dbActions.UpdateGuildsLegalsAsync();

        IReadOnlyDictionary<ulong, DiscordGuild> guilds = _botService.GetDiscordGuilds;
        if (guilds.Count is 0)
        {
            await context.EditResponseAsync(GeneralTextConstants.NoGuildFound);
            return;
        }

        await SendMessageAsync(guilds, GeneralTextConstants.LegalsReset);

        await context.EditResponseAsync(GeneralTextConstants.MessageSentToAll);
    }

    [Command("send-bot-wide-message")]
    [Description("Sends a message to all servers the bot is in.")]
    public ValueTask SendBotWideMessageAsync
    (
        SlashCommandContext context,
        [Description("The message you want to send.")][MinMaxLength(1, 2000)] string message
    )
    {
        ArgumentNullException.ThrowIfNull(context);

        return SendBotWideMessageCoreAsync(context, message);
    }

    private async ValueTask SendBotWideMessageCoreAsync(SlashCommandContext context, string message)
    {
        _logger.CommandRequested(nameof(SendBotWideMessageAsync), context.User.Username);

        if (string.IsNullOrWhiteSpace(message))
        {
            await context.RespondAsync(GeneralTextConstants.AdminBotWideMessageEmpty);
            return;
        }

        await context.DeferResponseAsync();

        IReadOnlyDictionary<ulong, DiscordGuild> guilds = _botService.GetDiscordGuilds;
        if (guilds.Count is 0)
        {
            await context.EditResponseAsync(GeneralTextConstants.NoGuildFound);
            return;
        }

        await SendMessageAsync(guilds, message);

        await context.EditResponseAsync(GeneralTextConstants.MessageSentToAll);
    }

    [Command("view-logs")]
    [Description("View the logs of the bot.")]
    public ValueTask ViewLogsAsync
    (
        SlashCommandContext context,
        [Description("The log file you want to read.")][SlashAutoCompleteProvider<AzzyViewLogsAutocomplete>] string? logfile = null
    )
    {
        ArgumentNullException.ThrowIfNull(context);

        return ViewLogsCoreAsync(context, logfile);
    }

    private async ValueTask ViewLogsCoreAsync(SlashCommandContext context, string? logfile)
    {
        _logger.CommandRequested(nameof(ViewLogsAsync), context.User.Username);

        await context.DeferResponseAsync();

        string fileDate;
        if (!string.IsNullOrWhiteSpace(logfile))
        {
            fileDate = Path.GetFileNameWithoutExtension(logfile).Split("_")[1];
            logfile = Path.Join(_logsDirectory, Path.GetFileName(logfile));
        }
        else
        {
            fileDate = _timeProvider.GetLocalNow().ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
            logfile = LogFileUtils.GetLogFiles(_logsDirectory).First().FullName;
        }

        // The bot still writes to its newest log, and the answer deletes its file, so it gets a copy.
        using TemporaryFolder folder = new();
        string copyPath = Path.Join(folder.FullName, "bot.log");
        await CopyLogAsync(logfile, copyPath);

        // A further file of the same day has its number after the date.
        string day = fileDate[..int.Min(fileDate.Length, "yyyy-MM-dd".Length)];
        string shownDate = (DateOnly.TryParseExact(day, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out DateOnly date))
            ? date.ToString("d", CultureConstants.UserText)
            : fileDate;

        await FileAnswer.SendAsync(context, $"Here are the logs from **{shownDate}**.", copyPath, $"{fileDate}.log");
    }

    private static async Task CopyLogAsync(string sourcePath, string targetPath)
    {
        await using FileStream source = new(sourcePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
        await using FileStream target = new(targetPath, FileMode.CreateNew, FileAccess.Write, FileShare.None);
        await source.CopyToAsync(target);
    }

    private async ValueTask SendMessageAsync(IReadOnlyDictionary<ulong, DiscordGuild> guilds, string message)
    {
        const string DirectMessageAddition = "\n\nYou receive this message directly because you haven't provided a notification channel in your server.";
        string newMessage = message.Replace("""\n""", Environment.NewLine, StringComparison.OrdinalIgnoreCase);
        IReadOnlyList<GuildEntity> databaseGuilds = await _dbActions.ReadGuildsAsync(GuildIncludes.Preferences);
        foreach (DiscordGuild guild in guilds.Values)
        {
            GuildEntity? guildEntity = databaseGuilds.FirstOrDefault(e => e.UniqueId == guild.Id);
            if (guildEntity is null)
            {
                _logger.DatabaseGuildNotFound(guild.Id);
                continue;
            }

            if (guildEntity.ConfigSet && guildEntity.Preferences.AdminNotifyChannelId is not 0)
            {
                await _botService.SendMessageAsync(guildEntity.Preferences.AdminNotifyChannelId, newMessage);
            }
            else
            {
                DiscordMember owner = await guild.GetGuildOwnerAsync();
                string ownerMessage = newMessage;
                if (newMessage.Length < 2000 - DirectMessageAddition.Length)
                    ownerMessage += DirectMessageAddition;

                await owner.SendMessageAsync(ownerMessage);
            }
        }

        if (_settings.BotAnnouncementChannelId is not 0)
        {
            await _botService.SendMessageAsync(_settings.BotAnnouncementChannelId, newMessage);
            _logger.BotWideMessageSent(guilds.Count + 1);
        }
        else
        {
            _logger.BotWideMessageSent(guilds.Count);
        }
    }
}
