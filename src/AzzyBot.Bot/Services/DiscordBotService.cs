using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Security;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;

using AzzyBot.Bot.Commands.Checks;
using AzzyBot.Bot.Helpers;
using AzzyBot.Bot.Logging;
using AzzyBot.Bot.Resources;
using AzzyBot.Bot.Services.Interfaces;
using AzzyBot.Bot.Settings;
using AzzyBot.Bot.Structs;
using AzzyBot.Bot.Utilities;
using AzzyBot.Core.Helpers;
using AzzyBot.Core.Models;
using AzzyBot.Core.Utilities;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging;
using AzzyBot.Data.Services.Interfaces;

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

namespace AzzyBot.Bot.Services;

public sealed class DiscordBotService(ILogger<DiscordBotService> logger, IOptions<AzzyBotSettings> settings, IDbActions dbActions, DiscordClient client) : IDiscordBotService
{
    private readonly ILogger<DiscordBotService> _logger = logger;
    private readonly AzzyBotSettings _settings = settings.Value;
    private readonly IDbActions _dbActions = dbActions;
    private readonly DiscordClient _client = client;

    public async Task<bool> CheckChannelPermissionsAsync(DiscordMember member, ulong channelId, DiscordPermissions permissions)
    {
        ArgumentNullException.ThrowIfNull(member);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(channelId);

        DiscordChannel? channel = await GetDiscordChannelAsync(channelId);
        if (channel is null)
        {
            _logger.DiscordItemNotFound(nameof(DiscordChannel), channelId);
            return false;
        }

        return channel.PermissionsFor(member).HasAllPermissions(permissions);
    }

    public async Task CheckPermissionsAsync(DiscordGuild guild, ulong[] channelIds)
    {
        ArgumentNullException.ThrowIfNull(guild);
        ArgumentNullException.ThrowIfNull(channelIds);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(channelIds.Length);

        DiscordMember? member = await GetDiscordMemberAsync(guild.Id);
        if (member is null)
        {
            _logger.DiscordItemNotFound(nameof(DiscordMember), guild.Id);
            return;
        }

        await CheckPermissionsCoreAsync(guild, member, channelIds);
    }

    public async Task CheckPermissionsAsync(GuildEntity guildEntity)
    {
        ArgumentNullException.ThrowIfNull(guildEntity);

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

            foreach (AzuraCastStationPreferencesEntity station in guildEntity.AzuraCast.Stations.Select(s => s.Preferences))
            {
                if (station.FileUploadChannelId is not 0)
                    channels.Add(station.FileUploadChannelId);

                if (station.RequestsChannelId is not 0)
                    channels.Add(station.RequestsChannelId);
            }
        }

        await _dbActions.UpdateGuildAsync(guildEntity.UniqueId, updateLastPermissionCheck: true);

        await CheckPermissionsCoreAsync(guild, member, channels);
    }

    public async Task CheckPermissionsAsync(IReadOnlyList<GuildEntity> guilds)
    {
        ArgumentNullException.ThrowIfNull(guilds);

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
        // The user of the bot is unknown before its first connection to Discord
        if (userId is 0 && _client.CurrentUser is null)
            return null;

        DiscordGuild? guild = await _client.GetGuildAsync(guildId);
        DiscordMember? member = null;

        if (guild is not null)
            member = await guild.GetMemberAsync((userId is not 0) ? userId : _client.CurrentUser.Id);

        return member;
    }

    public async Task DeleteResponseWithKeyAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        if (!HasKeyOption(context) || context.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            return;

        try
        {
            await context.DeleteResponseAsync();
        }
        catch (NotFoundException)
        {
            // The command has already deleted it
        }
        catch (Exception ex) when (ex is DiscordException or HttpRequestException or TaskCanceledException)
        {
            _logger.UnableToDeleteResponse(ex.Message);
        }
    }

    public async Task LogExceptionAsync(Exception ex, DateTimeOffset timestamp, SlashCommandContext? ctx = null, string? jsonMessage = null)
    {
        ArgumentNullException.ThrowIfNull(ex);

        _logger.ExceptionOccurred(ex);

        // Handle the special case when it's a command exception
        string timestampString = timestamp.ToString("yyyy-MM-dd HH:mm:ss:fffffff", CultureInfo.InvariantCulture);
        DiscordEmbed embed;
        if (ctx is not null)
        {
            DiscordMessage? discordMessage = null;
            try
            {
                discordMessage = await AcknowledgeExceptionAsync(ctx);
            }
            catch (Exception answerEx) when (answerEx is DiscordException or HttpRequestException or TaskCanceledException)
            {
                // The report goes to the error channel even when the user gets no answer
                _logger.UnableToAnswerFailure(answerEx.Message);
            }

            string? message = discordMessage?.JumpLink.ToString();
            string guild = $"{ctx.Guild?.Name} ({ctx.Guild?.Id})";
            string userMention = $"{ctx.User.GlobalName} ({ctx.User.Id})";
            string commandName = ctx.Command.FullName;
            Dictionary<string, string> commandOptions = new(ctx.Command.Parameters.Count);
            ProcessOptions(ctx.Arguments, commandOptions);

            AzzyExceptionEmbedStruct values = new()
            {
                Exception = ex,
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
            AzzyExceptionEmbedStruct values = new()
            {
                Exception = ex,
                Timestamp = timestampString,
                JsonMessage = jsonMessage
            };

            embed = CreateExceptionEmbed(values);
        }

        try
        {
            bool messageSent;
            if (!string.IsNullOrWhiteSpace(ex.StackTrace))
            {
                List<string> filePaths = new(2);
                SerializableExceptionsModel serEx = new(ex);
                string fileTimestamp = timestampString.Replace(" ", "_", StringComparison.OrdinalIgnoreCase).Replace(":", "-", StringComparison.OrdinalIgnoreCase);
                string jsonEx = JsonSerializer.Serialize(serEx, JsonSourceGen.Default.SerializableExceptionsModel);
                string exFileName = $"AzzyBotException_{fileTimestamp}.json";
                string exTempFilePath = await FileOperations.CreateTempFileAsync(jsonEx, exFileName);
                filePaths.Add(exTempFilePath);

                if (!string.IsNullOrEmpty(jsonMessage))
                {
                    string jsonFileName = $"AzzyBotJson_{fileTimestamp}.json";
                    string jsonTempFilePath = await FileOperations.CreateTempFileAsync(jsonMessage, jsonFileName);
                    filePaths.Add(jsonTempFilePath);
                }

                messageSent = await SendMessageAsync(_settings.ErrorChannelId, embeds: [embed], filePaths: [exTempFilePath]);
                FileOperations.DeleteFiles(filePaths);
            }
            else
            {
                messageSent = await SendMessageAsync(_settings.ErrorChannelId, embeds: [embed]);
            }

            if (!messageSent)
                _logger.UnableToSendMessage("Error message was not sent");
        }
        catch (Exception e) when (e is IOException or NotSupportedException or SecurityException or UnauthorizedAccessException)
        {
            _logger.UnableToLogException(e.ToString());
        }
    }

    public async Task RespondToChecksExceptionAsync(ChecksFailedException ex, SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(ex);
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild);

        DiscordMessageBuilder builder = new();
        builder.WithAllowedMention(RoleMention.All);

        ContextCheckFailedData? moduleActivatedCheck = ex.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is ModuleActivatedCheckAttribute);
        if (moduleActivatedCheck is not null)
        {
            string reply = string.Empty;
            switch (moduleActivatedCheck.ErrorMessage)
            {
                case ModuleCheckMessages.AzuraCastIsNull:
                    reply = "The AzuraCast module is not activated, you are unable to use commands from it.";
                    break;

                case ModuleCheckMessages.GuildIsNull:
                    reply = "Your server is not registered within the bot.";
                    break;

                case ModuleCheckMessages.LegalsNotAccepted:
                    reply = GeneralStrings.LegalsNotAccepted;
                    break;

                case ModuleCheckMessages.ModuleNotFound:
                    reply = "The requested module was not found, what have you done?";
                    break;
            }

            builder.WithContent(reply);
            await AnswerFailureAsync(context, builder);
            return;
        }

        // For a slash command the library looks only at the permissions of the bot, and its text does not name them
        RequirePermissionsAttribute? permissionCheck = ex.Errors.Select(static e => e.ContextCheckAttribute).OfType<RequirePermissionsAttribute>().FirstOrDefault();
        if (permissionCheck is not null)
        {
            builder.WithContent($"I don't have the required permissions to execute this command!\nI need these Discord permissions in this channel: {string.Join(", ", permissionCheck.BotPermissions.AsEnumerable())}.");
            await AnswerFailureAsync(context, builder);
            return;
        }

        ContextCheckFailedData? administratorCheck = ex.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is AdministratorCheckAttribute);
        if (administratorCheck is not null)
        {
            builder.WithContent(administratorCheck.ErrorMessage);
            await AnswerFailureAsync(context, builder);
            return;
        }

        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(context.Guild.Id, loadPrefs: true, loadStations: true, loadStationPrefs: true);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(context.Guild.Id);
            return;
        }

        ContextCheckFailedData? azuraCastOnlineCheck = ex.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is AzuraCastOnlineCheckAttribute);
        if (azuraCastOnlineCheck is not null)
        {
            builder.WithContent($"The AzuraCast instance is currently offline!\nPlease contact <@&{azuraCast.Preferences.InstanceAdminRoleId}>.");
            await AnswerFailureAsync(context, builder);
            return;
        }

        ContextCheckFailedData? azuraCastDiscordPermCheck = ex.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is AzuraCastDiscordPermCheckAttribute);
        if (azuraCastDiscordPermCheck is not null)
        {
            string message = "You don't have the required permissions to execute this command!\nPlease contact {0}.";
            string[] info = azuraCastDiscordPermCheck.ErrorMessage.Split(':');

            if (info.Length is 0 && azuraCastDiscordPermCheck.ErrorMessage is "Instance")
            {
                message = message.Replace("{0}", $"<@&{azuraCast.Preferences.InstanceAdminRoleId}>", StringComparison.OrdinalIgnoreCase);
            }
            else if (info.Length is 2)
            {
                AzuraCastStationEntity? station = azuraCast.Stations.FirstOrDefault(s => s.StationId == Convert.ToInt32(info[1], CultureInfo.InvariantCulture));
                if (station is null)
                {
                    _logger.DatabaseAzuraCastStationNotFound(context.Guild.Id, azuraCast.Id, Convert.ToInt32(info[1], CultureInfo.InvariantCulture));
                    return;
                }

                if (info[0] is "Station")
                {
                    message = message.Replace("{0}", $"<@&{station.Preferences.StationAdminRoleId}>", StringComparison.OrdinalIgnoreCase);
                }
                else if (info[0] is "DJ")
                {
                    message = message.Replace("{0}", $"<@&{((station.Preferences.StationDjRoleId is 0) ? station.Preferences.StationAdminRoleId : station.Preferences.StationDjRoleId)}>", StringComparison.OrdinalIgnoreCase);
                }
            }

            builder.WithContent(message);
            await AnswerFailureAsync(context, builder);
            return;
        }

        ContextCheckFailedData? azuraCastFeatureCheck = ex.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is FeatureAvailableCheckAttribute);
        if (azuraCastFeatureCheck is not null)
        {
            builder.WithContent($"This feature is not activated on this station! Please inform <@&{azuraCastFeatureCheck.ErrorMessage}>.");
            await AnswerFailureAsync(context, builder);
            return;
        }

        ContextCheckFailedData? azuraCastDiscordChannelCheck = ex.Errors.FirstOrDefault(static e => e.ContextCheckAttribute is AzuraCastDiscordChannelCheckAttribute);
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

    public async Task RespondToInvalidAddressAsync(string optionName, SlashCommandContext context)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(optionName);
        ArgumentNullException.ThrowIfNull(context);

        DiscordMessageBuilder builder = new()
        {
            Content = GeneralStrings.AddressInvalid.Replace("{OPTION}", optionName, StringComparison.Ordinal)
        };

        await AnswerFailureAsync(context, builder);
    }

    public Task<bool> SendMessageAsync(ulong channelId, string? content = null, IReadOnlyList<DiscordEmbed>? embeds = null, IReadOnlyList<string>? filePaths = null, IMention[]? mentions = null)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(channelId);

        return SendMessageCoreAsync(async builder =>
        {
            DiscordChannel? channel = await GetDiscordChannelAsync(channelId);
            if (channel is null)
            {
                _logger.UnableToSendMessage($"{nameof(channel)} is null");
                return;
            }

            DiscordMember? dMember = await GetDiscordMemberAsync(channel.Guild.Id);
            if (dMember is null)
            {
                _logger.UnableToSendMessage($"Bot is not a member of server: {channel.Guild.Name} ({channel.Guild.Id})");
                return;
            }

            if (!channel.PermissionsFor(dMember).HasAllPermissions([DiscordPermission.SendMessages, DiscordPermission.ViewChannel]))
            {
                _logger.UnableToSendMessage($"Bot has no permission to send messages in channel: {channel.Name} ({channel.Id})");
                return;
            }

            await channel.SendMessageAsync(builder);
        }, content, embeds, filePaths, mentions);
    }

    public Task<bool> SendMessageToOwnerAsync(ulong guildId, string? content = null, IReadOnlyList<DiscordEmbed>? embeds = null, IReadOnlyList<string>? filePaths = null)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(guildId);

        return SendMessageCoreAsync(async builder =>
        {
            DiscordGuild? guild = GetDiscordGuild(guildId);
            if (guild is null)
            {
                _logger.UnableToSendMessage($"{nameof(guildId)} is null");
                return;
            }

            DiscordMember? dMember = await GetDiscordMemberAsync(guildId);
            if (dMember is null)
            {
                _logger.UnableToSendMessage($"Bot is not a member of server: {guild.Name} ({guildId})");
                return;
            }

            DiscordUser owner = await guild.GetGuildOwnerAsync();

            await owner.SendMessageAsync(builder);
        }, content, embeds, filePaths);
    }

    public async Task SetBotStatusAsync(int status, int type, string doing, Uri? url = null, bool reset = false)
    {
        if (reset)
        {
            await _client.UpdateStatusAsync(new DiscordActivity("Music", DiscordActivityType.ListeningTo), DiscordUserStatus.Online, shardId: 0);
            return;
        }

        DiscordActivity activity = SetBotStatusActivity(type, doing, url);
        DiscordUserStatus newStatus = SetBotStatusUserStatus(status);

        // The bot has one shard. Without its number the call fails after a resumed connection, because DSharpPlus still counts it as closed.
        await _client.UpdateStatusAsync(activity, newStatus, shardId: 0);
    }

    public DiscordActivity SetBotStatusActivity(int type, string doing, Uri? url)
    {
        DiscordActivityType activityType;
        if (Enum.IsDefined(typeof(DiscordActivityType), type))
        {
            activityType = (DiscordActivityType)type;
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

        DiscordUserStatus userStatus = (DiscordUserStatus)status;
        _logger.BotStatusUserStatusSet(userStatus.ToString());

        return userStatus;
    }

    private static Task<DiscordMessage?> AcknowledgeExceptionAsync(SlashCommandContext ctx)
    {
        DiscordMessageBuilder builder = new()
        {
            Content = $"An unexpected error occurred. Our team has been notified and is working on a fix.\nJoin our support server for more information: {UriStrings.DiscordSupportServer}"
        };

        return AnswerFailureAsync(ctx, builder);
    }

    private static async Task<DiscordMessage?> AnswerFailureAsync(SlashCommandContext ctx, DiscordMessageBuilder builder)
    {
        // The response with the key is deleted, and an ephemeral answer has no link for the error report
        if (HasKeyOption(ctx))
        {
            if (ctx.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            {
                await ctx.RespondAsync(new DiscordInteractionResponseBuilder(builder).AsEphemeral());
            }
            else
            {
                await ctx.FollowupAsync(new DiscordFollowupMessageBuilder(builder).AsEphemeral());
            }

            return null;
        }

        switch (ctx.Interaction.ResponseState)
        {
            case DiscordInteractionResponseState.Unacknowledged:
                await ctx.RespondAsync(builder);
                return null;

            case DiscordInteractionResponseState.Deferred:
                return await ctx.EditResponseAsync(builder);

            case DiscordInteractionResponseState.Replied:
                return await ctx.FollowupAsync(builder);

            default:
                throw new InvalidOperationException("Unknown response state");
        }
    }

    private static bool HasKeyOption(SlashCommandContext context)
        => context.Options.Any(static o => IsKeyOption(o.Name));

    private static bool IsKeyOption(string name)
        => name.Contains("key", StringComparison.OrdinalIgnoreCase);

    private static void ProcessOptions(IReadOnlyDictionary<CommandParameter, object?> parameters, Dictionary<string, string> commandParameters)
    {
        ArgumentNullException.ThrowIfNull(parameters);

        foreach (KeyValuePair<CommandParameter, object?> kvp in parameters)
        {
            string name = kvp.Key.Name;
            string value = kvp.Value?.ToString() ?? "undefined";

            // The report goes to a Discord channel, so it only says that a key was set
            if (kvp.Value is not null && IsKeyOption(name))
                value = "set, not shown";

            if (!string.IsNullOrEmpty(name) && value is not "0")
                commandParameters.Add(name, value);
        }
    }

    private async Task CheckPermissionsCoreAsync(DiscordGuild guild, DiscordMember member, IEnumerable<ulong> channelIds)
    {
        List<ulong> channelNotAccessible = [];
        foreach (ulong channelId in channelIds)
        {
            DiscordChannel? channel = await GetDiscordChannelAsync(channelId);
            if (channel is null)
            {
                _logger.DiscordItemNotFound(nameof(DiscordChannel), channelId);
                continue;
            }

            if (!channel.PermissionsFor(member).HasAllPermissions([DiscordPermission.SendMessages, DiscordPermission.ViewChannel]))
                channelNotAccessible.Add(channelId);
        }

        if (channelNotAccessible.Count is 0)
            return;

        StringBuilder builder = new();
        builder.AppendLine(CultureInfo.InvariantCulture, $"I don't have the required permissions in server **{guild.Name}** to send messages in channel(s):");
        foreach (ulong channelId in channelNotAccessible)
        {
            DiscordChannel? dChannel = await GetDiscordChannelAsync(channelId);
            if (dChannel is null)
            {
                _logger.DiscordItemNotFound(nameof(DiscordChannel), channelId);
                continue;
            }

            builder.AppendLine(CultureInfo.InvariantCulture, $"- {dChannel.Mention}");
        }

        builder.AppendLine("Please review your permission set.");

        DiscordMember owner = await guild.GetGuildOwnerAsync();
        await owner.SendMessageAsync(builder.ToString());
    }

    private DiscordEmbedBuilder CreateExceptionEmbed(in AzzyExceptionEmbedStruct values)
    {
        string os = HardwareStats.GetSystemOs;
        string arch = HardwareStats.GetSystemOsArch;
        string botName = SoftwareStats.GetAppName;
        string botVersion = SoftwareStats.GetAppVersion;
        // The user of the bot is unknown before its first connection to Discord
        string? botIconUrl = _client.CurrentUser?.AvatarUrl;

        DiscordEmbedBuilder builder = new()
        {
            Title = values.Exception.GetType().Name,
            Description = (values.Exception.Message.Length is <= 4096) ? values.Exception.Message : "Description too big for embed.",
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
            StringBuilder sb = new();
            foreach (KeyValuePair<string, string> kvp in values.CommandOptions)
            {
                sb.AppendLine(CultureInfo.InvariantCulture, $"**{kvp.Key}**: {kvp.Value}");
            }

            builder.AddField("Options", sb.ToString());
        }

        builder.AddField("OS", os);
        builder.AddField("Arch", arch);
        builder.WithAuthor(botName, UriStrings.BugReportUri, botIconUrl);
#if DEBUG || DOCKER_DEBUG
        builder.WithFooter($"Version: {botVersion} / {Environments.Development.ToUpperInvariant()}");
#else
        builder.WithFooter($"Version: {botVersion} / {Environments.Production.ToUpperInvariant()}");
#endif

        return builder;
    }

    private async Task<bool> SendMessageCoreAsync(Func<DiscordMessageBuilder, Task> sendAction, string? content = null, IReadOnlyList<DiscordEmbed>? embeds = null, IReadOnlyList<string>? filePaths = null, IMention[]? mentions = null)
    {
        DiscordMessageBuilder builder = new();

        if (!string.IsNullOrWhiteSpace(content))
            builder.WithContent(content);

        if (embeds?.Count > 0)
        {
            if (embeds.Count > 10)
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
            builder.WithAllowedMentions(mentions);

        List<FileStream> streams = new(10);
        if (filePaths?.Count > 0)
        {
            const int maxFileSize = FileSizes.DiscordFileSize;
            long allFileSize = 0;

            foreach (string path in filePaths)
            {
                FileInfo fileInfo = new(path);
                if (fileInfo.Length > maxFileSize || allFileSize > maxFileSize)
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
        catch (Exception e) when (e is UnauthorizedException or NotFoundException or BadRequestException or ServerErrorException or HttpRequestException or TaskCanceledException)
        {
            _logger.UnableToSendMessage(e.Message);
        }

        // If filePaths are provided, the streams are automatically there too
        if (filePaths is { Count: > 0 })
        {
            foreach (FileStream stream in streams)
            {
                await stream.DisposeAsync();
            }

            foreach (string path in filePaths)
            {
                FileOperations.DeleteFile(path);
            }
        }

        return success;
    }
}
