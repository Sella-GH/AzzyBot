using System;
using System.Net.Http;

using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Commands.AzuraCast;
using AzzyBot.Bot.Commands.General;
using AzzyBot.Bot.CronJobs.AzuraCast;
using AzzyBot.Bot.CronJobs.General;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Services.MusicStreaming;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Logging.General;

public static partial class LoggerActions
{
#if DEBUG
    [LoggerMessage(LogLevel.Debug, "Cluster logging test interval {I}")]
    public static partial void ClusterLoggingTest(this ILogger<DebugGroup> logger, int i);
#endif

    [LoggerMessage(LogLevel.Debug, "Starting logfile cleanup")]
    public static partial void LogfileCleanupStart(this ILogger<LogfileCleaningJob> logger);

    [LoggerMessage(LogLevel.Debug, "Logfile cleanup completed, {Count} logfiles deleted")]
    public static partial void LogfileCleanupComplete(this ILogger<LogfileCleaningJob> logger, int count);

    [LoggerMessage(LogLevel.Debug, "Notified guild {GuildId} in channel {ChannelId} about deletion")]
    public static partial void BackgroundServiceGuildDeletionNotified(this ILogger<CoreService> logger, ulong guildId, ulong channelId);

    [LoggerMessage(LogLevel.Debug, "Notified owner of guild {GuildId} about deletion")]
    public static partial void BackgroundServiceGuildDeletionNotifiedOwner(this ILogger<CoreService> logger, ulong guildId);

    [LoggerMessage(LogLevel.Debug, "Notified guild {GuildId} in channel {ChannelId} about unused guild")]
    public static partial void BackgroundServiceGuildUnusedNotified(this ILogger<CoreService> logger, ulong guildId, ulong channelId);

    [LoggerMessage(LogLevel.Debug, "Notified owner of guild {GuildId} about unused guild")]
    public static partial void BackgroundServiceGuildUnusedNotifiedOwner(this ILogger<CoreService> logger, ulong guildId);

    [LoggerMessage(LogLevel.Debug, "Creating work items for: {Item}")]
    public static partial void BackgroundServiceWorkItem(this ILogger<AzuraRequestJob> logger, string item);

    [LoggerMessage(LogLevel.Debug, "Station {GuildId}-{InstanceId}-{DatabaseId}-{StationId} has different files")]
    public static partial void BackgroundServiceStationFilesChanged(this ILogger<AzuraCastFileService> logger, int guildId, int instanceId, int databaseId, int stationId);

    [LoggerMessage(LogLevel.Debug, "Instance {GuildId}-{InstanceId} is {Status}")]
    public static partial void BackgroundServiceInstanceStatus(this ILogger<AzuraCastPingService> logger, int guildId, int instanceId, string status);

    [LoggerMessage(LogLevel.Debug, "Song request {RequestId} from {GuildId}-{InstanceId}-{DatabaseId}-{StationId} is waiting {Time} seconds")]
    public static partial void BackgroundServiceSongRequestWaiting(this ILogger<AzuraRequestJob> logger, string requestId, int guildId, int instanceId, int databaseId, int stationId, int time);

    [LoggerMessage(LogLevel.Debug, "Song request {RequestId} from {GuildId}-{InstanceId}-{DatabaseId}-{StationId} requeued")]
    public static partial void BackgroundServiceSongRequestRequeued(this ILogger<AzuraRequestJob> logger, string requestId, int guildId, int instanceId, int databaseId, int stationId);

    [LoggerMessage(LogLevel.Debug, "Song request {RequestId} from {GuildId}-{InstanceId}-{DatabaseId}-{StationId} finished")]
    public static partial void BackgroundServiceSongRequestFinished(this ILogger<AzuraRequestJob> logger, string requestId, int guildId, int instanceId, int databaseId, int stationId);

    [LoggerMessage(LogLevel.Debug, "AzuraCastDiscordPermission is {Permission}")]
    public static partial void AzuraCastDiscordPermission(this ILogger<AzuraCastDiscordPermissionCheck> logger, string permission);

    [LoggerMessage(LogLevel.Debug, "User {User} is not connected to a voice channel")]
    public static partial void UserNotConnected(this ILogger<MusicStreamingService> logger, string user);

    [LoggerMessage(LogLevel.Debug, "Setting channelId to 0 because user is not connected to a voice channel")]
    public static partial void UserNotConnectedSetChannelId(this ILogger<MusicStreamingService> logger);

    [LoggerMessage(LogLevel.Debug, "The status request to a new AzuraCast instance failed with {ExceptionName}")]
    public static partial void NewInstanceStatusFailed(this ILogger<ConfigGroup> logger, string exceptionName);

    [LoggerMessage(LogLevel.Debug, "Expected failure of a {Type} request to {Uri} with exception name {ExceptionMessage}")]
    public static partial void WebRequestExpectedFailure(this ILogger logger, HttpMethod type, Uri uri, string exceptionMessage);

    [LoggerMessage(LogLevel.Information, "Starting {Name} in version {Version} on {Os}-{Architecture} using .NET {Dotnet}")]
    public static partial void BotStarting(this ILogger<CoreServiceHost> logger, string name, string version, string os, string architecture, string dotnet);

    [LoggerMessage(LogLevel.Information, "Invite me using the following url: {Invite}")]
    public static partial void InviteUrl(this ILogger<DiscordBotServiceHost> logger, string invite);

    [LoggerMessage(LogLevel.Information, "Status of HTTP/3 QUIC Support: {Quic}")]
    public static partial void Http3QuicSupport(this ILogger<WebRequestService> logger, bool quic);

    [LoggerMessage(LogLevel.Information, "Command {Command} requested by {User} to execute")]
    public static partial void CommandRequested(this ILogger logger, string command, string user);

    [LoggerMessage(LogLevel.Information, "Commands error is: ")]
    public static partial void CommandsErrorType(this ILogger<DiscordCommandsErrorHandler> logger, Exception exception);

    [LoggerMessage(LogLevel.Information, "Starting Database Reencryption")]
    public static partial void DatabaseReencryptionStart(this ILogger<CoreServiceHost> logger);

    [LoggerMessage(LogLevel.Information, "Database Reencryption completed")]
    public static partial void DatabaseReencryptionComplete(this ILogger<CoreServiceHost> logger);

    [LoggerMessage(LogLevel.Information, "Starting database cleanup of unused guilds.")]
    public static partial void DatabaseUnusedGuildsStart(this ILogger<AzzyBotInactiveGuildJob> logger);

    [LoggerMessage(LogLevel.Information, "Database cleanup of {Unused} unused guilds completed, {Notified} guilds were notified, {Deleted} were deleted.")]
    public static partial void DatabaseUnusedGuildsComplete(this ILogger<AzzyBotInactiveGuildJob> logger, int unused, int notified, int deleted);

    [LoggerMessage(LogLevel.Information, "AzzyBot joined the following Guild: {Guild}")]
    public static partial void GuildCreated(this ILogger<DiscordGuildsHandler> logger, string guild);

    [LoggerMessage(LogLevel.Information, "AzzyBot was removed from the following Guild: {Guild}")]
    public static partial void GuildDeleted(this ILogger<DiscordGuildsHandler> logger, string guild);

    [LoggerMessage(LogLevel.Information, "The following guild is unavailable due to an outage: {Guild}")]
    public static partial void GuildUnavailable(this ILogger<DiscordGuildsHandler> logger, string guild);

    [LoggerMessage(LogLevel.Information, "Sent the bot-wide info message to {Count} guilds")]
    public static partial void BotWideMessageSent(this ILogger<AdminGroup> logger, int count);

    [LoggerMessage(LogLevel.Information, "Bot status activity type set to {ActivityType} with doing '{Doing}'")]
    public static partial void BotStatusActivitySet(this ILogger<DiscordBotService> logger, string activityType, string doing);

    [LoggerMessage(LogLevel.Information, "Bot status stream URL set to {Url}")]
    public static partial void BotStatusStreamUrlSet(this ILogger<DiscordBotService> logger, string url);

    [LoggerMessage(LogLevel.Information, "Bot status user status set to {UserStatus}")]
    public static partial void BotStatusUserStatusSet(this ILogger<DiscordBotService> logger, string userStatus);

    [LoggerMessage(LogLevel.Information, "An update for Azzy is available! Please update now to version: {Version} to get the latest fixes and improvements.")]
    public static partial void UpdateAvailable(this ILogger<UpdaterService> logger, string version);

    [LoggerMessage(LogLevel.Information, "Stopping AzzyBot")]
    public static partial void BotStopping(this ILogger<CoreServiceHost> logger);

    [LoggerMessage(LogLevel.Warning, "AzzyBot is not connected to Discord!")]
    public static partial void BotNotConnected(this ILogger<DiscordBotService> logger);

    [LoggerMessage(LogLevel.Warning, "Commands error occurred!")]
    public static partial void CommandsError(this ILogger<DiscordCommandsErrorHandler> logger);

    [LoggerMessage(LogLevel.Warning, "Could not fetch channel for id {Id}")]
    public static partial void ChannelNotFound(this ILogger<DiscordBotService> logger, ulong id);

    [LoggerMessage(LogLevel.Warning, "Could not fetch message for id {Id} in channel {ChannelId} in guild {GuildId}")]
    public static partial void MessageNotFound(this ILogger logger, ulong id, ulong channelId, ulong guildId);

    [LoggerMessage(LogLevel.Warning, "Too many Embeds for SendMessageAsync action. Expected only 10 but got {Embeds}. Only the first 10 are added and the others discarded!")]
    public static partial void TooManyEmbeds(this ILogger<DiscordBotService> logger, int embeds);

    [LoggerMessage(LogLevel.Warning, "Could not find discord item {Item} for guild {Guild}")]
    public static partial void DiscordItemNotFound(this ILogger logger, string item, ulong guild);

    [LoggerMessage(LogLevel.Warning, "Could not find referenced command {Command}")]
    public static partial void CommandNotFound(this ILogger<AzuraCastDiscordPermissionCheck> logger, string command);

    [LoggerMessage(LogLevel.Warning, "Bot status activity type {Type} is not defined, falling back to ListeningTo")]
    public static partial void BotStatusActivityTypeNotDefined(this ILogger<DiscordBotService> logger, int type);

    [LoggerMessage(LogLevel.Warning, "Bot status activity type Streaming requires a URL, falling back to Playing")]
    public static partial void BotStatusStreamingRequiresUrl(this ILogger<DiscordBotService> logger);

    [LoggerMessage(LogLevel.Warning, "Bot status user status {Status} is not defined, falling back to Online")]
    public static partial void BotStatusUserStatusNotDefined(this ILogger<DiscordBotService> logger, int status);

    [LoggerMessage(LogLevel.Warning, "Bot status activity type Streaming requires a Twitch or YouTube URL, falling back to Playing")]
    public static partial void BotStatusStreamingInvalidUrl(this ILogger<DiscordBotService> logger);

    [LoggerMessage(LogLevel.Warning, "Unable to send message to default channel in guild {GuildId} to notify about creation.")]
    public static partial void UnableToNotifyGuildCreated(this ILogger<DiscordGuildsHandler> logger, ulong guildId);

    [LoggerMessage(LogLevel.Warning, "Bot is ratelimited on uri: {Uri} retrying in {Time} seconds")]
    public static partial void BotRatelimited(this ILogger<WebRequestService> logger, Uri uri, double time);

    [LoggerMessage(LogLevel.Warning, "Unable to notify admins or owner of guild {GuildName} ({GuildId}) about leaving")]
    public static partial void UnableToNotifyUnusedGuildDeleted(this ILogger<CoreService> logger, string guildName, ulong guildId);

    [LoggerMessage(LogLevel.Warning, "Unable to notify admins or owner of guild {GuildName} ({GuildId}) about being unused")]
    public static partial void UnableToNotifyUnusedGuildUnused(this ILogger<CoreService> logger, string guildName, ulong guildId);

    [LoggerMessage(LogLevel.Warning, "Could not find local file for station {Station} (db: {DatabaseId}) in instance {Instance} in guild {Guild}")]
    public static partial void LocalFileNotFound(this ILogger<AzuraCastApiService> logger, int station, int databaseId, int instance, int guild);

    [LoggerMessage(LogLevel.Warning, "Could not fetch local file content for station {Station} (db: {DatabaseId}) in instance {Instance} in guild {Guild}")]
    public static partial void LocalFileContentNotFound(this ILogger<AzuraCastApiService> logger, int station, int databaseId, int instance, int guild);

    [LoggerMessage(LogLevel.Warning, "Refused to connect to the host {Host}, because it leads to an address that is not public: {Addresses}. If the bot should connect to it, add the IP address to {Setting} in the settings file, or the name if you control its DNS.")]
    public static partial void PrivateHostRefused(this ILogger<PrivateHostGuard> logger, string host, string addresses, string setting);

    [LoggerMessage(LogLevel.Warning, "Latest online version of the bot is empty")]
    public static partial void OnlineVersionEmpty(this ILogger<UpdaterService> logger);

    [LoggerMessage(LogLevel.Warning, "Could not delete the folder of a playlist export: {ExceptionMessage}")]
    public static partial void UnableToDeleteExportFolder(this ILogger<AzuraCastGroup> logger, string exceptionMessage);

    [LoggerMessage(LogLevel.Warning, "Body of online version could not be deserialised")]
    public static partial void OnlineVersionUnserializable(this ILogger<UpdaterService> logger);

    [LoggerMessage(LogLevel.Error, "An error occurred while logging the exception to discord: {ExceptionMessage}")]
    public static partial void UnableToLogException(this ILogger<DiscordBotService> logger, string exceptionMessage);

    [LoggerMessage(LogLevel.Error, "An error occurred while sending a message to discord: {ExceptionMessage}")]
    public static partial void UnableToSendMessage(this ILogger<DiscordBotService> logger, string exceptionMessage);

    [LoggerMessage(LogLevel.Error, "The provided uri is invalid: {Uri}")]
    public static partial void WebInvalidUri(this ILogger<WebRequestService> logger, Uri uri);

    [LoggerMessage(LogLevel.Error, "The {Type} request to {Uri} failed with error: {ExceptionMessage}")]
    public static partial void WebRequestFailed(this ILogger<WebRequestService> logger, HttpMethod type, string exceptionMessage, Uri uri);

    [LoggerMessage(LogLevel.Critical, "An exception occurred: ")]
    public static partial void ExceptionOccurred(this ILogger<DiscordBotService> logger, Exception exception);

    [LoggerMessage(LogLevel.Information, "Read the settings from {SettingsFile}")]
    public static partial void SettingsFileLoaded(this ILogger logger, string settingsFile);

    [LoggerMessage(LogLevel.Critical, "The host terminated unexpectedly: ")]
    public static partial void HostTerminated(this ILogger logger, Exception exception);

    [LoggerMessage(LogLevel.Critical, "I'm not inside the server with the id {Id} - please invite me to my hometown or I won't start!")]
    public static partial void NotInHomeGuild(this ILogger<DiscordGuildsHandler> logger, ulong id);

    [LoggerMessage(LogLevel.Critical, "You removed me from my hometown server with the id {Id}! I'm going to shutdown now.")]
    public static partial void RemovedFromHomeGuild(this ILogger<DiscordGuildsHandler> logger, ulong id);
}
