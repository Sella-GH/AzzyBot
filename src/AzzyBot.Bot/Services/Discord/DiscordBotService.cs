using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Security;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.Discord;
using AzzyBot.Bot.Resources;
using AzzyBot.Bot.Serialization.General;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Settings;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Models.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Models.General;
using AzzyBot.Data.Services.General;

using DSharpPlus;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Exceptions;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;
using DSharpPlus.Exceptions;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Services.Discord;

internal sealed class DiscordBotService(ILogger<DiscordBotService> logger, IOptions<AzzyBotSettings> settings, IDbActions dbActions, DiscordClient client, TimeProvider timeProvider) : IDiscordBotService
{
    private readonly ILogger<DiscordBotService> _logger = logger;
    private readonly AzzyBotSettings _settings = settings.Value;
    private readonly IDbActions _dbActions = dbActions;
    private readonly DiscordClient _client = client;
    private readonly TimeProvider _timeProvider = timeProvider;

    private bool CheckIfClientIsConnected
        => _client.AllShardsConnected;

    public Task<bool> CheckChannelPermissionsAsync(DiscordMember member, ulong channelId, DiscordPermissions permissions)
    {
        ArgumentNullException.ThrowIfNull(member);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(channelId);

        return CheckChannelPermissionsCoreAsync(member, channelId, permissions);
    }

    private async Task<bool> CheckChannelPermissionsCoreAsync(DiscordMember member, ulong channelId, DiscordPermissions permissions)
    {
        DiscordChannel? channel = await GetDiscordChannelAsync(channelId);
        if (channel is null)
        {
            _logger.DiscordItemNotFound(nameof(DiscordChannel), channelId);
            return false;
        }

        return (await channel.GetPermissionsForMemberAsync(member)).HasAllPermissions(permissions);
    }

    public Task CheckPermissionsAsync(DiscordGuild guild, ReadOnlyMemory<ulong> channelIds)
    {
        ArgumentNullException.ThrowIfNull(guild);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(channelIds.Length, nameof(channelIds));

        return CheckPermissionsInChannelsCoreAsync(guild, channelIds);
    }

    public Task CheckPermissionsAsync(GuildEntity guildEntity, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(guildEntity);

        return CheckPermissionsOfGuildCoreAsync(guildEntity, cancellationToken);
    }

    public Task CheckPermissionsAsync(IReadOnlyList<GuildEntity> guilds, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(guilds);

        return CheckPermissionsOfGuildsCoreAsync(guilds, cancellationToken);
    }

    private async Task CheckPermissionsInChannelsCoreAsync(DiscordGuild guild, ReadOnlyMemory<ulong> channelIds)
    {
        DiscordMember? member = await GetDiscordMemberAsync(guild.Id);
        if (member is null)
        {
            _logger.DiscordItemNotFound(nameof(DiscordMember), guild.Id);
            return;
        }

        await CheckPermissionsCoreAsync(guild, member, channelIds);
    }

    private async Task CheckPermissionsOfGuildCoreAsync(GuildEntity guildEntity, CancellationToken cancellationToken)
    {
        DiscordGuild? guild = GetDiscordGuild(guildEntity.UniqueId);
        if (guild is null)
        {
            _logger.DatabaseGuildNotFound(guildEntity.UniqueId);
            return;
        }

        DiscordMember? member = await GetDiscordMemberAsync(guild.Id);
        if (member is null)
        {
            _logger.DiscordItemNotFound(nameof(DiscordMember), guild.Id);
            return;
        }

        List<ulong> channels = [];
        if (guildEntity.UniqueId == _settings.ServerId)
        {
            channels.Add(_settings.ErrorChannelId);
            channels.Add(_settings.NotificationChannelId);
        }

        if (guildEntity.Preferences.AdminNotifyChannelId is not 0)
            channels.Add(guildEntity.Preferences.AdminNotifyChannelId);

        if (guildEntity.AzuraCast is not null)
        {
            if (guildEntity.AzuraCast.Preferences.NotificationChannelId is not 0)
                channels.Add(guildEntity.AzuraCast.Preferences.NotificationChannelId);

            if (guildEntity.AzuraCast.Preferences.OutagesChannelId is not 0)
                channels.Add(guildEntity.AzuraCast.Preferences.OutagesChannelId);

            foreach (AzuraCastStationPreferencesEntity station in guildEntity.AzuraCast.Stations.Select(static s => s.Preferences))
            {
                if (station.FileUploadChannelId is not 0)
                    channels.Add(station.FileUploadChannelId);

                if (station.RequestsChannelId is not 0)
                    channels.Add(station.RequestsChannelId);
            }
        }

        GuildUpdate guildUpdate = new() { UpdateLastPermissionCheck = true };
        await _dbActions.UpdateGuildAsync(guildEntity.UniqueId, guildUpdate, cancellationToken);

        ulong[] channelArray = [.. channels];
        await CheckPermissionsCoreAsync(guild, member, channelArray);
    }

    private async Task CheckPermissionsOfGuildsCoreAsync(IReadOnlyList<GuildEntity> guilds, CancellationToken cancellationToken)
    {
        foreach (GuildEntity guild in guilds)
        {
            cancellationToken.ThrowIfCancellationRequested();

            await CheckPermissionsAsync(guild, cancellationToken);
        }
    }

    public async Task<DiscordChannel?> GetDiscordChannelAsync(ulong channelId)
    {
        try
        {
            return await _client.GetChannelAsync(channelId);
        }
        catch (NotFoundException)
        {
            _logger.ChannelNotFound(channelId);
            return null;
        }
    }

    public DiscordGuild? GetDiscordGuild(ulong guildId = 0)
    {
        if (guildId is 0)
            guildId = _settings.ServerId;

        return GetDiscordGuilds.Select(static g => g.Value).FirstOrDefault(g => g.Id == guildId);
    }

    public IReadOnlyDictionary<ulong, DiscordGuild> GetDiscordGuilds
        => _client.Guilds;

    public async Task<DiscordMember?> GetDiscordMemberAsync(ulong guildId, ulong userId = 0)
    {
        DiscordGuild? guild = await _client.GetGuildAsync(guildId);
        DiscordMember? member = null;

        if (guild is not null)
            member = await guild.GetMemberAsync((userId is not 0) ? userId : _client.CurrentUser.Id);

        return member;
    }

    public Task LogExceptionAsync(Exception exception, DateTimeOffset timestamp, SlashCommandContext? context = null, string? jsonMessage = null)
    {
        ArgumentNullException.ThrowIfNull(exception);

        return LogExceptionCoreAsync(exception, timestamp, context, jsonMessage);
    }

    private async Task LogExceptionCoreAsync(Exception exception, DateTimeOffset timestamp, SlashCommandContext? context, string? jsonMessage)
    {
        _logger.ExceptionOccurred(exception);

        string timestampString = timestamp.ToString("G", CultureConstants.UserText);
        DiscordEmbed embed;
        if (context is not null)
        {
            DiscordMessage? discordMessage = null;
            try
            {
                discordMessage = await AcknowledgeExceptionAsync(context);
            }
            catch (Exception answerException) when (answerException is DiscordException or HttpRequestException or OperationCanceledException)
            {
                // The report goes to the error channel even when the user gets no answer.
                _logger.UnableToSendMessage(answerException.ToString());
            }

            string? message = discordMessage?.JumpLink.ToString();
            string guild = $"{context.Guild?.Name} ({context.Guild?.Id})";
            string userMention = $"{context.User.GlobalName} ({context.User.Id})";
            string commandName = context.Command.FullName;
            IReadOnlyDictionary<string, string> commandOptions = ErrorReportOptions.Describe(context.Arguments);

            AzzyExceptionEmbed values = new()
            {
                Exception = exception,
                Timestamp = timestampString,
                JsonMessage = jsonMessage,
                Guild = guild,
                Message = message,
                UserMention = userMention,
                CommandName = commandName,
                CommandOptions = commandOptions
            };

            embed = ErrorReportEmbed.BuildAzzyExceptionEmbed(values, _client.CurrentUser);
        }
        else
        {
            AzzyExceptionEmbed values = new()
            {
                Exception = exception,
                Timestamp = timestampString,
                JsonMessage = jsonMessage
            };

            embed = ErrorReportEmbed.BuildAzzyExceptionEmbed(values, _client.CurrentUser);
        }

        try
        {
            bool messageSent;
            if (!string.IsNullOrWhiteSpace(exception.StackTrace))
            {
                // No token: the report of a failure is also written while the bot stops.
                SerializableException serializableException = new(exception);
                string fileTimestamp = timestamp.ToString("yyyy-MM-dd_HH-mm-ss-fffffff", CultureInfo.InvariantCulture);
                string exceptionJson = JsonSerializer.Serialize(serializableException, JsonSourceGen.Default.SerializableException);
                using TemporaryFolder folder = new();
                string exceptionFilePath = Path.Join(folder.FullName, $"AzzyBotException_{fileTimestamp}.json");
                await FileSharedUtils.WriteToFileAsync(exceptionFilePath, exceptionJson, CancellationToken.None);

                messageSent = await SendMessageAsync(_settings.ErrorChannelId, embeds: [embed], filePaths: [exceptionFilePath]);
            }
            else
            {
                messageSent = await SendMessageAsync(_settings.ErrorChannelId, embeds: [embed]);
            }

            if (!messageSent)
                _logger.UnableToSendMessage("Error message was not sent");
        }
        catch (Exception loggingException) when (loggingException is IOException or NotSupportedException or SecurityException or UnauthorizedAccessException)
        {
            _logger.UnableToLogException(loggingException.ToString());
        }
    }

    public Task RespondToRequestExceptionAsync(AzuraCastRequestException exception, SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(exception);
        ArgumentNullException.ThrowIfNull(context);

        DiscordMessageBuilder builder = new();
        builder.WithContent(exception.DescribeForUser());

        return AnswerFailureAsync(context, builder);
    }

    public Task RespondToChecksExceptionAsync(ChecksFailedException exception, SlashCommandContext context, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(exception);
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        // Discord takes the answer to a command over HTTP, so a shard that reconnects is no reason to leave the user without one.
        return RespondToChecksExceptionCoreAsync(exception, context, context.Guild, cancellationToken);
    }

    private async Task RespondToChecksExceptionCoreAsync(ChecksFailedException exception, SlashCommandContext context, DiscordGuild guild, CancellationToken cancellationToken)
    {
        // A check that threw has refused nothing, so its text is no answer for the user.
        Exception? thrown = exception.Errors.Select(static e => e.Exception).FirstOrDefault(static e => e is not null);
        if (thrown is not null)
        {
            // It also answers with AcknowledgeExceptionAsync.
            await LogExceptionAsync(thrown, _timeProvider.GetLocalNow(), context, (thrown as DiscordException)?.JsonMessage);
            return;
        }

        DiscordMessageBuilder builder = new();
        builder.WithAllowedMention(RoleMention.All);

        ContextCheckFailedData? moduleActivatedCheck = exception.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is ModuleActivatedCheckAttribute);
        if (moduleActivatedCheck is not null)
        {
            string reply = string.Empty;
            switch (moduleActivatedCheck.ErrorMessage)
            {
                case ModuleCheckTextConstants.AzuraCastIsNull:
                    reply = GeneralTextConstants.AzuraCastNotActivated;
                    break;

                case ModuleCheckTextConstants.GuildIsNull:
                    reply = "Your server is not registered within the bot.";
                    break;

                case ModuleCheckTextConstants.LegalsNotAccepted:
                    reply = GeneralTextConstants.LegalsNotAccepted;
                    break;

                case ModuleCheckTextConstants.ModuleNotFound:
                    reply = "The requested module was not found, what have you done?";
                    break;

                default:
                    break;
            }

            builder.WithContent(reply);
            await AnswerFailureAsync(context, builder);
            return;
        }

        // For a slash command the library looks only at the permissions of the bot, and its text does not name them.
        RequirePermissionsAttribute? permissionCheck = exception.Errors.Select(static e => e.ContextCheckAttribute).OfType<RequirePermissionsAttribute>().FirstOrDefault();
        if (permissionCheck is not null)
        {
            builder.WithContent($"I don't have the required permissions to execute this command!\nI need these Discord permissions in this channel: {string.Join(", ", permissionCheck.BotPermissions.AsEnumerable())}.");
            await AnswerFailureAsync(context, builder);
            return;
        }

        // These return the text for the user, and none needs an AzuraCast instance.
        ContextCheckFailedData? memberCheck = exception.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is DiscordAdministratorCheckAttribute or DiscordAttachFilesCheckAttribute or StationRoleOrAdministratorCheckAttribute);
        if (memberCheck is not null)
        {
            builder.WithContent(memberCheck.ErrorMessage);
            await AnswerFailureAsync(context, builder);
            return;
        }

        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guild.Id, AzuraCastIncludes.Preferences | AzuraCastIncludes.Stations | AzuraCastIncludes.StationPreferences, cancellationToken);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guild.Id);
            builder.WithContent(GeneralTextConstants.AzuraCastNotActivated);
            await AnswerFailureAsync(context, builder);
            return;
        }

        ContextCheckFailedData? azuraCastOnlineCheck = exception.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is AzuraCastOnlineCheckAttribute);
        if (azuraCastOnlineCheck is not null)
        {
            builder.WithContent($"The AzuraCast instance is currently offline!\nPlease contact <@&{azuraCast.Preferences.InstanceAdminRoleId}>.");
            await AnswerFailureAsync(context, builder);
            return;
        }

        ContextCheckFailedData? azuraCastDiscordPermissionCheck = exception.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is AzuraCastDiscordPermissionCheckAttribute);
        if (azuraCastDiscordPermissionCheck is not null)
        {
            builder.WithContent(AzuraCastPermissionReply.Build(azuraCastDiscordPermissionCheck.ErrorMessage, azuraCast));
            await AnswerFailureAsync(context, builder);
            return;
        }

        ContextCheckFailedData? azuraCastFeatureCheck = exception.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is AzuraCastFeatureCheckAttribute);
        if (azuraCastFeatureCheck is not null)
        {
            builder.WithContent($"This feature is not activated on this station! Please inform <@&{azuraCastFeatureCheck.ErrorMessage}>.");
            await AnswerFailureAsync(context, builder);
            return;
        }

        ContextCheckFailedData? azuraCastDiscordChannelCheck = exception.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is AzuraCastDiscordChannelCheckAttribute);
        if (azuraCastDiscordChannelCheck is not null)
        {
            if (ulong.TryParse(azuraCastDiscordChannelCheck.ErrorMessage, out ulong channelId) && channelId is not 0)
            {
                builder.WithContent($"This command is only usable in: <#{channelId}>");
                await AnswerFailureAsync(context, builder);
                return;
            }

            builder.WithContent("This command is unable to use in this channel!");
            await AnswerFailureAsync(context, builder);
            return;
        }

        await AcknowledgeExceptionAsync(context);
    }

    public Task RespondToInvalidAddressAsync(string optionName, SlashCommandContext context)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(optionName);
        ArgumentNullException.ThrowIfNull(context);

        return RespondToInvalidAddressCoreAsync(optionName, context);
    }

    private static async Task RespondToInvalidAddressCoreAsync(string optionName, SlashCommandContext context)
    {
        DiscordMessageBuilder builder = new()
        {
            Content = GeneralTextConstants.AddressInvalid.Replace("{OPTION}", optionName, StringComparison.Ordinal)
        };

        await AnswerFailureAsync(context, builder);
    }

    public Task<bool> SendMessageAsync(ulong channelId, string? content = null, IReadOnlyList<DiscordEmbed>? embeds = null, IReadOnlyList<string>? filePaths = null, ReadOnlyMemory<IMention>? mentions = null)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(channelId);

        return SendChannelMessageCoreAsync(channelId, content, embeds, filePaths, mentions);
    }

    private async Task<bool> SendChannelMessageCoreAsync(ulong channelId, string? content, IReadOnlyList<DiscordEmbed>? embeds, IReadOnlyList<string>? filePaths, ReadOnlyMemory<IMention>? mentions)
    {
        return await SendMessageCoreAsync
        (
            async builder =>
            {
                DiscordChannel? channel = await GetDiscordChannelAsync(channelId);
                if (channel is null)
                {
                    _logger.UnableToSendMessage($"{nameof(channel)} is null");
                    return false;
                }

                DiscordMember? discordMember = await GetDiscordMemberAsync(channel.Guild.Id);
                if (discordMember is null)
                {
                    _logger.UnableToSendMessage($"Bot is not a member of server: {channel.Guild.Name} ({channel.Guild.Id})");
                    return false;
                }

                if (!(await channel.GetPermissionsForMemberAsync(discordMember)).HasAllPermissions([DiscordPermission.SendMessages, DiscordPermission.ViewChannel]))
                {
                    _logger.UnableToSendMessage($"Bot has no permission to send messages in channel: {channel.Name} ({channel.Id})");
                    return false;
                }

                await channel.SendMessageAsync(builder);

                return true;
            },
            content, embeds, filePaths, mentions
        );
    }

    public Task<bool> SendMessageToOwnerAsync(ulong guildId, string? content = null, IReadOnlyList<DiscordEmbed>? embeds = null, IReadOnlyList<string>? filePaths = null)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(guildId);

        return SendMessageToOwnerCoreAsync(guildId, content, embeds, filePaths);
    }

    private async Task<bool> SendMessageToOwnerCoreAsync(ulong guildId, string? content, IReadOnlyList<DiscordEmbed>? embeds, IReadOnlyList<string>? filePaths)
    {
        return await SendMessageCoreAsync
        (
            async builder =>
            {
                DiscordGuild? guild = GetDiscordGuild(guildId);
                if (guild is null)
                {
                    _logger.UnableToSendMessage($"{nameof(guildId)} is null");
                    return false;
                }

                DiscordMember? discordMember = await GetDiscordMemberAsync(guildId);
                if (discordMember is null)
                {
                    _logger.UnableToSendMessage($"Bot is not a member of server: {guild.Name} ({guildId})");
                    return false;
                }

                DiscordUser owner = await guild.GetGuildOwnerAsync();

                await owner.SendMessageAsync(builder);

                return true;
            },
            content, embeds, filePaths
        );
    }

    public async Task SetBotStatusAsync(int status, int type, string doing, Uri? url = null, bool reset = false)
    {
        if (reset)
        {
            await _client.UpdateStatusAsync(new DiscordActivity("Music", DiscordActivityType.ListeningTo), DiscordUserStatus.Online);
            return;
        }

        DiscordActivity activity = SetBotStatusActivity(type, doing, url);
        DiscordUserStatus newStatus = SetBotStatusUserStatus(status);

        await _client.UpdateStatusAsync(activity, newStatus);
    }

    public DiscordActivity SetBotStatusActivity(int type, string doing, Uri? url)
    {
        DiscordActivityType activityType;
        if (Enum.IsDefined(typeof(DiscordActivityType), type))
        {
            activityType = Enum.Parse<DiscordActivityType>(type.ToString(CultureInfo.InvariantCulture));
        }
        else
        {
            _logger.BotStatusActivityTypeNotDefined(type);
            activityType = DiscordActivityType.ListeningTo;
        }

        string[] allowedStreamingHosts = ["twitch", "youtube"];
        bool isValidStreamingUrl = url is not null && Array.Exists(allowedStreamingHosts, h => url.Host.Contains(h, StringComparison.OrdinalIgnoreCase));

        if (activityType is DiscordActivityType.Streaming && !isValidStreamingUrl)
        {
            if (url is null)
            {
                _logger.BotStatusStreamingRequiresUrl();
            }
            else
            {
                _logger.BotStatusStreamingInvalidUrl();
            }

            activityType = DiscordActivityType.Playing;
        }

        DiscordActivity activity = new(doing, activityType);

        if (activityType is DiscordActivityType.Streaming && url is not null)
        {
            activity.StreamUrl = url.OriginalString;
            _logger.BotStatusStreamUrlSet(url.OriginalString);
        }

        _logger.BotStatusActivitySet(activityType.ToString(), doing);

        return activity;
    }

    public DiscordUserStatus SetBotStatusUserStatus(int status)
    {
        if (!Enum.IsDefined(typeof(DiscordUserStatus), status))
        {
            _logger.BotStatusUserStatusNotDefined(status);
            return DiscordUserStatus.Online;
        }

        DiscordUserStatus userStatus = Enum.Parse<DiscordUserStatus>(status.ToString(CultureInfo.InvariantCulture));
        _logger.BotStatusUserStatusSet(userStatus.ToString());

        return userStatus;
    }

    private static async Task<DiscordMessage?> AcknowledgeExceptionAsync(SlashCommandContext context)
    {
        DiscordMessageBuilder builder = new()
        {
            Content = $"An unexpected error occurred. Our team has been notified and is working on a fix.\nJoin our support server for more information: {UriStrings.DiscordSupportServer}"
        };

        return await AnswerFailureAsync(context, builder);
    }

    /// <summary>
    /// Answers a command that was refused or that failed, and returns the message when others can open it.
    /// Discord shows the options of a command above its response, so with a secret among them the response goes and only the user sees the answer.
    /// </summary>
    /// <exception cref="InvalidOperationException">The state of the response is unknown.</exception>
    private static async Task<DiscordMessage?> AnswerFailureAsync(SlashCommandContext context, DiscordMessageBuilder builder)
    {
        bool hasSecret = ErrorReportOptions.HasSecret(context.Arguments);

        switch (context.Interaction.ResponseState)
        {
            case DiscordInteractionResponseState.Unacknowledged:
                IDiscordMessageBuilder answer = (hasSecret)
                    ? new DiscordInteractionResponseBuilder(builder).AsEphemeral()
                    : builder;

                await context.RespondAsync(answer);
                return null;

            case DiscordInteractionResponseState.Deferred or DiscordInteractionResponseState.Replied when hasSecret:
                try
                {
                    await context.DeleteResponseAsync();
                }
                catch (NotFoundException)
                {
                    // The command deleted its response before it failed.
                }

                await context.FollowupAsync(new DiscordFollowupMessageBuilder(builder).AsEphemeral());
                return null;

            case DiscordInteractionResponseState.Deferred:
                return await context.EditResponseAsync(builder);

            case DiscordInteractionResponseState.Replied:
                return await context.FollowupAsync(builder);

            default:
                throw new InvalidOperationException("Unknown response state.");
        }
    }

    private async Task CheckPermissionsCoreAsync(DiscordGuild guild, DiscordMember member, ReadOnlyMemory<ulong> channelIds)
    {
        List<ulong> channelNotAccessible = [];
        ulong[] channelArray = [.. channelIds.Span];
        for (int i = 0; i < channelArray.Length; i++)
        {
            ulong channelId = channelArray[i];
            DiscordChannel? channel = await GetDiscordChannelAsync(channelId);
            if (channel is null)
            {
                _logger.DiscordItemNotFound(nameof(DiscordChannel), channelId);
                continue;
            }

            if (!(await channel.GetPermissionsForMemberAsync(member)).HasAllPermissions([DiscordPermission.SendMessages, DiscordPermission.ViewChannel]))
                channelNotAccessible.Add(channelId);
        }

        if (channelNotAccessible.Count is 0)
            return;

        StringBuilder builder = new();
        builder.AppendLine(CultureConstants.UserText, $"I don't have the required permissions in server **{guild.Name}** to send messages in channel(s):");
        foreach (ulong channelId in channelNotAccessible)
        {
            DiscordChannel? discordChannel = await GetDiscordChannelAsync(channelId);
            if (discordChannel is null)
            {
                _logger.DiscordItemNotFound(nameof(DiscordChannel), channelId);
                continue;
            }

            builder.AppendLine(CultureConstants.UserText, $"- {discordChannel.Mention}");
        }

        builder.AppendLine("Please review your permission set.");

        DiscordMember owner = await guild.GetGuildOwnerAsync();
        await owner.SendMessageAsync(builder.ToString());
    }

    private async Task<bool> SendMessageCoreAsync(Func<DiscordMessageBuilder, Task<bool>> sendAction, string? content = null, IReadOnlyList<DiscordEmbed>? embeds = null, IReadOnlyList<string>? filePaths = null, ReadOnlyMemory<IMention>? mentions = null)
    {
        if (!CheckIfClientIsConnected)
        {
            _logger.BotNotConnected();
            return false;
        }

        DiscordMessageBuilder builder = new();

        if (!string.IsNullOrWhiteSpace(content))
            builder.WithContent(content);

        if (embeds?.Count > 0)
        {
            if (embeds.Count is > 10)
            {
                _logger.TooManyEmbeds(embeds.Count);
                builder.AddEmbeds(embeds.Take(10));
            }
            else
            {
                builder.AddEmbeds(embeds);
            }
        }

        if (mentions is not null)
            builder.WithAllowedMentions([.. mentions.Value.Span]);

        bool success = false;
        await using (MessageAttachments attachments = new(filePaths ?? []))
        {
            try
            {
                attachments.AttachTo(builder, FileSizeConstants.DiscordFileSize);
                success = await sendAction(builder);
            }
            catch (Exception exception) when (exception is UnauthorizedException or NotFoundException or BadRequestException or ServerErrorException)
            {
                _logger.UnableToSendMessage(exception.Message);
            }
        }

        return success;
    }
}
