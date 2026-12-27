using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Security;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;

using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.Discord;
using AzzyBot.Bot.Resources;
using AzzyBot.Bot.Serialization.General;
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
using DSharpPlus.Commands.Trees;
using DSharpPlus.Entities;
using DSharpPlus.Exceptions;

using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Services.Discord;

public sealed class DiscordBotService(ILogger<DiscordBotService> logger, IOptions<AzzyBotSettings> settings, IDbActions dbActions, DiscordClient client) : IDiscordBotService
{
    private readonly ILogger<DiscordBotService> _logger = logger;
    private readonly AzzyBotSettings _settings = settings.Value;
    private readonly IDbActions _dbActions = dbActions;
    private readonly DiscordClient _client = client;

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

    public Task CheckPermissionsAsync(GuildEntity guildEntity)
    {
        ArgumentNullException.ThrowIfNull(guildEntity);

        return CheckPermissionsOfGuildCoreAsync(guildEntity);
    }

    public Task CheckPermissionsAsync(IReadOnlyList<GuildEntity> guilds)
    {
        ArgumentNullException.ThrowIfNull(guilds);

        return CheckPermissionsOfGuildsCoreAsync(guilds);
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

    private async Task CheckPermissionsOfGuildCoreAsync(GuildEntity guildEntity)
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
        await _dbActions.UpdateGuildAsync(guildEntity.UniqueId, guildUpdate);

        ulong[] channelArray = [.. channels];
        await CheckPermissionsCoreAsync(guild, member, channelArray);
    }

    private async Task CheckPermissionsOfGuildsCoreAsync(IReadOnlyList<GuildEntity> guilds)
    {
        foreach (GuildEntity guild in guilds)
        {
            await CheckPermissionsAsync(guild);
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
            DiscordMessage? discordMessage = await AcknowledgeExceptionAsync(context);
            string? message = discordMessage?.JumpLink.ToString();
            string guild = $"{context.Guild?.Name} ({context.Guild?.Id})";
            string userMention = $"{context.User.GlobalName} ({context.User.Id})";
            string commandName = context.Command.FullName;
            Dictionary<string, string> commandOptions = new(context.Command.Parameters.Count, StringComparer.Ordinal);
            ProcessOptions(context.Arguments, commandOptions);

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

            embed = CreateExceptionEmbed(values);
        }
        else
        {
            AzzyExceptionEmbed values = new()
            {
                Exception = exception,
                Timestamp = timestampString,
                JsonMessage = jsonMessage
            };

            embed = CreateExceptionEmbed(values);
        }

        try
        {
            bool messageSent;
            if (!string.IsNullOrWhiteSpace(exception.StackTrace))
            {
                List<string> filePaths = [with(2)];
                SerializableException serializableException = new(exception);
                string fileTimestamp = timestamp.ToString("yyyy-MM-dd_HH-mm-ss-fffffff", CultureInfo.InvariantCulture);
                string exceptionJson = JsonSerializer.Serialize(serializableException, JsonSourceGen.Default.SerializableException);
                string exceptionFileName = $"AzzyBotException_{fileTimestamp}.json";
                string exceptionTemporaryFilePath = await FileSharedUtils.CreateTemporaryFileAsync(exceptionJson, exceptionFileName);
                filePaths.Add(exceptionTemporaryFilePath);

                if (!string.IsNullOrEmpty(jsonMessage))
                {
                    string jsonFileName = $"AzzyBotJson_{fileTimestamp}.json";
                    string jsonTemporaryFilePath = await FileSharedUtils.CreateTemporaryFileAsync(jsonMessage, jsonFileName);
                    filePaths.Add(jsonTemporaryFilePath);
                }

                messageSent = await SendMessageAsync(_settings.ErrorChannelId, embeds: [embed], filePaths: [exceptionTemporaryFilePath]);
                FileSharedUtils.DeleteFiles(filePaths);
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

    public Task RespondToChecksExceptionAsync(ChecksFailedException exception, SlashCommandContext context)
    {
        if (!CheckIfClientIsConnected)
        {
            _logger.BotNotConnected();
            return Task.CompletedTask;
        }

        ArgumentNullException.ThrowIfNull(exception);
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return RespondToChecksExceptionCoreAsync(exception, context, context.Guild);
    }

    private async Task RespondToChecksExceptionCoreAsync(ChecksFailedException exception, SlashCommandContext context, DiscordGuild guild)
    {
        DiscordMessageBuilder builder = new();
        builder.WithAllowedMention(RoleMention.All);

        ContextCheckFailedData? moduleActivatedCheck = exception.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is ModuleActivatedCheckAttribute);
        if (moduleActivatedCheck is not null)
        {
            string reply = string.Empty;
            switch (moduleActivatedCheck.ErrorMessage)
            {
                case ModuleCheckTextConstants.AzuraCastIsNull:
                    reply = "The AzuraCast module is not activated, you are unable to use commands from it.";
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
            await context.EditResponseAsync(builder);
            return;
        }

        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guild.Id, AzuraCastIncludes.Preferences | AzuraCastIncludes.Stations | AzuraCastIncludes.StationPreferences);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guild.Id);
            return;
        }

        ContextCheckFailedData? azuraCastOnlineCheck = exception.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is AzuraCastOnlineCheckAttribute);
        if (azuraCastOnlineCheck is not null)
        {
            builder.WithContent($"The AzuraCast instance is currently offline!\nPlease contact <@&{azuraCast.Preferences.InstanceAdminRoleId}>.");
            await context.EditResponseAsync(builder);
            return;
        }

        ContextCheckFailedData? azuraCastDiscordPermissionCheck = exception.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is AzuraCastDiscordPermissionCheckAttribute);
        if (azuraCastDiscordPermissionCheck is not null)
        {
            string message = "You don't have the required permissions to execute this command!\nPlease contact {0}.";
            string[] info = azuraCastDiscordPermissionCheck.ErrorMessage.Split(':');

            if (info.Length is 0 && string.Equals(azuraCastDiscordPermissionCheck.ErrorMessage, "Instance", StringComparison.Ordinal))
            {
                message = message.Replace("{0}", $"<@&{azuraCast.Preferences.InstanceAdminRoleId}>", StringComparison.OrdinalIgnoreCase);
            }
            else if (info.Length is 2)
            {
                AzuraCastStationEntity? station = azuraCast.Stations.FirstOrDefault(s => s.StationId == Convert.ToInt32(info[1], CultureInfo.InvariantCulture));
                if (station is null)
                {
                    _logger.DatabaseAzuraCastStationNotFound(guild.Id, azuraCast.Id, Convert.ToInt32(info[1], CultureInfo.InvariantCulture));
                    return;
                }

                if (string.Equals(info[0], "Station", StringComparison.Ordinal))
                {
                    message = message.Replace("{0}", $"<@&{station.Preferences.StationAdminRoleId}>", StringComparison.OrdinalIgnoreCase);
                }
                else if (string.Equals(info[0], "DJ", StringComparison.Ordinal))
                {
                    ulong djRoleId = (station.Preferences.StationDjRoleId is 0)
                        ? station.Preferences.StationAdminRoleId
                        : station.Preferences.StationDjRoleId;

                    message = message.Replace("{0}", $"<@&{djRoleId}>", StringComparison.OrdinalIgnoreCase);
                }
            }

            builder.WithContent(message);
            await context.EditResponseAsync(builder);
            return;
        }

        ContextCheckFailedData? azuraCastFeatureCheck = exception.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is AzuraCastFeatureCheckAttribute);
        if (azuraCastFeatureCheck is not null)
        {
            builder.WithContent($"This feature is not activated on this station! Please inform <@&{azuraCastFeatureCheck.ErrorMessage}>.");
            await context.EditResponseAsync(builder);
            return;
        }

        ContextCheckFailedData? azuraCastDiscordChannelCheck = exception.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is AzuraCastDiscordChannelCheckAttribute);
        if (azuraCastDiscordChannelCheck is not null)
        {
            if (ulong.TryParse(azuraCastDiscordChannelCheck.ErrorMessage, out ulong channelId) && channelId is not 0)
            {
                builder.WithContent($"This command is only usable in: <#{channelId}>");
                await context.EditResponseAsync(builder);
                return;
            }

            builder.WithContent("This command is unable to use in this channel!");
            await context.EditResponseAsync(builder);
            return;
        }

        await AcknowledgeExceptionAsync(context);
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
                    return;
                }

                DiscordMember? discordMember = await GetDiscordMemberAsync(channel.Guild.Id);
                if (discordMember is null)
                {
                    _logger.UnableToSendMessage($"Bot is not a member of server: {channel.Guild.Name} ({channel.Guild.Id})");
                    return;
                }

                if (!(await channel.GetPermissionsForMemberAsync(discordMember)).HasAllPermissions([DiscordPermission.SendMessages, DiscordPermission.ViewChannel]))
                {
                    _logger.UnableToSendMessage($"Bot has no permission to send messages in channel: {channel.Name} ({channel.Id})");
                    return;
                }

                await channel.SendMessageAsync(builder);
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
                    return;
                }

                DiscordMember? discordMember = await GetDiscordMemberAsync(guildId);
                if (discordMember is null)
                {
                    _logger.UnableToSendMessage($"Bot is not a member of server: {guild.Name} ({guildId})");
                    return;
                }

                DiscordUser owner = await guild.GetGuildOwnerAsync();

                await owner.SendMessageAsync(builder);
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

        switch (context.Interaction.ResponseState)
        {
            case DiscordInteractionResponseState.Unacknowledged:
                await context.RespondAsync(builder);
                return null;

            case DiscordInteractionResponseState.Deferred:
                return await context.EditResponseAsync(builder);

            case DiscordInteractionResponseState.Replied:
                return await context.FollowupAsync(builder);

            default:
                throw new InvalidOperationException("Unknown response state.");
        }
    }

    private static void ProcessOptions(IReadOnlyDictionary<CommandParameter, object?> parameters, Dictionary<string, string> commandParameters)
    {
        ArgumentNullException.ThrowIfNull(parameters);

        foreach (KeyValuePair<CommandParameter, object?> pair in parameters)
        {
            string name = pair.Key.Name;
            string value = $"{pair.Value}";
            if (string.IsNullOrEmpty(value))
                value = "undefined";

            if (!string.IsNullOrEmpty(name) && value is not "0")
                commandParameters.Add(name, value);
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

    private DiscordEmbedBuilder CreateExceptionEmbed(AzzyExceptionEmbed values)
    {
        string os = HardwareSharedUtils.GetSystemOs;
        string architecture = HardwareSharedUtils.GetSystemOsArchitecture;
        string botName = SoftwareSharedUtils.GetAppName;
        string botVersion = SoftwareSharedUtils.GetAppVersion;
        string botIconUrl = _client.CurrentUser.AvatarUrl;

        string description = (values.Exception.Message.Length is <= 4096)
            ? values.Exception.Message
            : "Description too big for embed.";

        DiscordEmbedBuilder builder = new()
        {
            Title = values.Exception.GetType().Name,
            Description = description,
            Color = DiscordColor.Red
        };

        if (!string.IsNullOrEmpty(values.JsonMessage))
            builder.AddField("Advanced Error", values.JsonMessage);

        builder.AddField("Timestamp", values.Timestamp);

        if (!string.IsNullOrEmpty(values.Exception.Source))
            builder.AddField("Source", values.Exception.Source);

        if (values.Guild is not null)
            builder.AddField("Guild", values.Guild);

        if (values.Message is not null)
            builder.AddField("Message", values.Message);

        if (values.UserMention is not null)
            builder.AddField("User", values.UserMention);

        if (!string.IsNullOrEmpty(values.CommandName))
            builder.AddField("Command", values.CommandName);

        if (values.CommandOptions?.Count is > 0)
        {
            StringBuilder stringBuilder = new();
            foreach (KeyValuePair<string, string> pair in values.CommandOptions)
            {
                stringBuilder.AppendLine(CultureConstants.UserText, $"**{pair.Key}**: {pair.Value}");
            }

            builder.AddField("Options", stringBuilder.ToString());
        }

        builder.AddField("OS", os);
        builder.AddField("Arch", architecture);
        builder.WithAuthor(botName, UriStrings.BugReportUri, botIconUrl);
#if DEBUG
        builder.WithFooter($"Version: {botVersion} / {Environments.Development.ToUpperInvariant()}");
#else
        builder.WithFooter($"Version: {botVersion} / {Environments.Production.ToUpperInvariant()}");
#endif

        return builder;
    }

    private async Task<bool> SendMessageCoreAsync(Func<DiscordMessageBuilder, Task> sendAction, string? content = null, IReadOnlyList<DiscordEmbed>? embeds = null, IReadOnlyList<string>? filePaths = null, ReadOnlyMemory<IMention>? mentions = null)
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

        List<FileStream> streams = [with(10)];
        if (filePaths?.Count > 0)
        {
            const int MaxFileSize = FileSizeConstants.DiscordFileSize;
            long allFileSize = 0;

            foreach (string path in filePaths)
            {
                FileInfo fileInfo = new(path);
                if (fileInfo.Length is > MaxFileSize || allFileSize is > MaxFileSize)
                    break;

                allFileSize += fileInfo.Length;

                FileStream stream = new(path, FileMode.Open, FileAccess.Read, FileShare.None);
                streams.Add(stream);
                builder.AddFile(Path.GetFileName(path), stream);
            }
        }

        bool success = false;
        try
        {
            await sendAction(builder);
            success = true;
        }
        catch (Exception exception) when (exception is UnauthorizedException or NotFoundException or BadRequestException or ServerErrorException)
        {
            _logger.UnableToSendMessage(exception.Message);
        }

        // If filePaths are provided, the streams are automatically there too.
        if (filePaths is { Count: > 0 })
        {
            foreach (FileStream stream in streams)
            {
                await stream.DisposeAsync();
            }

            foreach (string path in filePaths)
            {
                FileSharedUtils.DeleteFile(path);
            }
        }

        return success;
    }
}
