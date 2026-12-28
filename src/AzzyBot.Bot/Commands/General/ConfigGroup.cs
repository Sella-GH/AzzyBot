using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Net.Sockets;
using System.Threading.Tasks;

using AzzyBot.Bot.Autocompletes.AzuraCast;
using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Choices.General;
using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Enums.AzuraCast;
using AzzyBot.Bot.Enums.General;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Structs.AzuraCast;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Extensions.General;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Models.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ArgumentModifiers;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;
using DSharpPlus.EventArgs;
using DSharpPlus.Interactivity;
using DSharpPlus.Interactivity.Extensions;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Commands.General;

[Command("config")]
[RequireGuild]
[RequirePermissions(botPermissions: [], userPermissions: [DiscordPermission.Administrator])]
[ModuleActivatedCheck([AzzyModules.LegalTerms])]
[SuppressMessage("Maintainability", "CA1506:Avoid excessive class coupling", Justification = "A command group holds the commands of one name, and each of them brings the types of its answer (2026-12-28).")]
public sealed class ConfigGroup(ILogger<ConfigGroup> logger, IAzuraCastApiService azuraCastApi, ICronJobManager cronJobManager, IDbActions dbActions, IDiscordBotService botService, TimeProvider timeProvider, IAzuraCastLookupService lookup, IPrivateHostGuard privateHostGuard)
{
    private readonly ILogger<ConfigGroup> _logger = logger;
    private readonly IAzuraCastApiService _azuraCastApi = azuraCastApi;
    private readonly ICronJobManager _cronJobManager = cronJobManager;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;
    private readonly IAzuraCastLookupService _lookup = lookup;
    private readonly IPrivateHostGuard _privateHostGuard = privateHostGuard;

    private static string DescribeInstanceChange(int deletedStationKeys)
    {
        return (deletedStationKeys is 0)
            ? GeneralTextConstants.ConfigInstanceModified
            : $"{GeneralTextConstants.ConfigInstanceModified}\n{GeneralTextConstants.ConfigInstanceNewAddressStationKeysDeleted}";
    }

    /// <summary>
    /// The id of @everyone is the id of its server, and Discord does not list it among the roles of a member.
    /// </summary>
    private static bool IsEveryone(DiscordRole? role, DiscordGuild guild)
        => role?.Id == guild.Id;

    [Command("add-azuracast")]
    [DiscordAdministratorCheck]
    [Description("Add an AzuraCast instance to your server. This is a requirement to use the features.")]
    public ValueTask AddAzuraCastAsync
    (
        SlashCommandContext context,
        [Description("Set the base Url, an example: https://demo.azuracast.com/")][SecretOption] Uri url,
        [Description("Add an administrator api key. It's enough when it has the permission to access system information.")][SecretOption] string apiKey,
        [Description("Select the group that has the admin permissions on this instance.")] DiscordRole instanceAdminGroup,
        [Description("Select a channel to get general notifications about your azuracast installation.")][ChannelTypes(DiscordChannelType.Text)] DiscordChannel notificationChannel,
        [Description("Select a channel to get notifications when your azuracast installation is down.")][ChannelTypes(DiscordChannelType.Text)] DiscordChannel outagesChannel,
        [Description("Enable or disable the automatic check if the AzuraCast instance of your server is down.")][SlashChoiceProvider<BooleanEnableDisableStateProvider>] int serverStatus,
        [Description("Enable or disable the automatic check for AzuraCast updates.")][SlashChoiceProvider<BooleanEnableDisableStateProvider>] int updates,
        [Description("Enable or disable the addition of the changelog to the posted AzuraCast updates.")][SlashChoiceProvider<BooleanEnableDisableStateProvider>] int updatesChangelog
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return AddAzuraCastCoreAsync(context, context.Guild, url, apiKey, instanceAdminGroup, notificationChannel, outagesChannel, serverStatus, updates, updatesChangelog);
    }

    private async ValueTask AddAzuraCastCoreAsync(SlashCommandContext context, DiscordGuild discordGuild, Uri url, string apiKey, DiscordRole instanceAdminGroup, DiscordChannel notificationChannel, DiscordChannel outagesChannel, int serverStatus, int updates, int updatesChangelog)
    {
        _logger.CommandRequested(nameof(AddAzuraCastAsync), context.User.Username);

        if (url is null)
        {
            await RefuseAsync(context, GeneralTextConstants.ConfigInstanceUrlMissing);
            return;
        }

        if (instanceAdminGroup is null)
        {
            await RefuseAsync(context, GeneralTextConstants.ConfigInstanceAdminMissing);
            return;
        }

        if (IsEveryone(instanceAdminGroup, discordGuild))
        {
            await RefuseAsync(context, GeneralTextConstants.ConfigRoleEveryone);
            return;
        }

        if (notificationChannel is null)
        {
            await RefuseAsync(context, GeneralTextConstants.ConfigInstanceNotificationChannelMissing);
            return;
        }

        if (outagesChannel is null)
        {
            await RefuseAsync(context, GeneralTextConstants.ConfigInstanceOutageChannelMissing);
            return;
        }

        ulong guildId = discordGuild.Id;
        GuildEntity? guild = await _dbActions.ReadGuildAsync(guildId, GuildIncludes.Everything);
        if (guild is null)
        {
            _logger.DatabaseGuildNotFound(guildId);
            await RefuseAsync(context, GeneralTextConstants.GuildNotFound);
            return;
        }

        if (!guild.ConfigSet)
        {
            await RefuseAsync(context, GeneralTextConstants.CoreSettingsMissing);
            return;
        }

        AzuraCastEntity? azuraCast = guild.AzuraCast;
        if (azuraCast is not null)
        {
            await RefuseAsync(context, GeneralTextConstants.ConfigInstanceAlreadyExists);
            return;
        }

        Uri sanitizedUri = FormattingSharedUtils.SanitizeUri(url);
        string? refusal = await CheckNewInstanceAsync(sanitizedUri);
        if (refusal is not null)
        {
            await RefuseAsync(context, refusal);
            return;
        }

        AzuraCastSetup instanceSetup = new()
        {
            BaseUrl = sanitizedUri,
            ApiKey = apiKey,
            InstanceAdminGroup = instanceAdminGroup.Id,
            NotificationId = notificationChannel.Id,
            OutagesId = outagesChannel.Id,
            ServerStatus = serverStatus is 1,
            Updates = updates is 1,
            Changelog = updatesChangelog is 1
        };
        await _dbActions.CreateAzuraCastAsync(guildId, instanceSetup);

        await context.DeleteResponseAsync();
        await context.FollowupAsync(GeneralTextConstants.ConfigInstanceAdded);

        azuraCast = await _dbActions.ReadAzuraCastAsync(guildId, AzuraCastIncludes.Checks | AzuraCastIncludes.Preferences | AzuraCastIncludes.Guild);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guildId);
            return;
        }

        _cronJobManager.RunAzzyBotCheckPermissionsJob(discordGuild, [notificationChannel.Id, outagesChannel.Id]);
        if (azuraCast.Checks.ServerStatus)
            _cronJobManager.RunAzuraStatusPingJob(azuraCast);
    }

    /// <summary>
    /// Asks the status of an instance that is about to be stored.
    /// </summary>
    /// <returns>Why the instance is refused, or <see langword="null"/> when it answers.</returns>
    [SuppressMessage("Design", "CA1031:Do not catch general exception types", Justification = "This is just a hard check.")]
    private async Task<string?> CheckNewInstanceAsync(Uri url)
    {
        AzuraStatus? status = null;
        PrivateHostException? privateHost = null;
        try
        {
            status = await _azuraCastApi.GetInstanceStatusAsync(url);
        }
        catch (Exception exception)
        {
            // Only log the exceptions here, we want to check if the instance is reachable.
            _logger.NewInstanceStatusFailed(exception.GetType().Name);
            privateHost = PrivateHostException.Find(exception);
        }

        if (privateHost is not null)
            return DescribePrivateHost(privateHost);

        return (status is null)
            ? GeneralTextConstants.ConfigInstanceUnreachable.Replace("{URL}", url.OriginalString, StringComparison.OrdinalIgnoreCase)
            : null;
    }

    private static string DescribePrivateHost(PrivateHostException refusal)
        => GeneralTextConstants.ConfigInstancePrivateHost.Replace("{HOST}", refusal.Host, StringComparison.OrdinalIgnoreCase);

    [Command("add-azuracast-station")]
    [Description("Add an AzuraCast station to your instance.")]
    [ModuleActivatedCheck([AzzyModules.AzuraCast])]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.InstanceAdminGroup])]
    public ValueTask AddAzuraCastStationAsync
    (
        SlashCommandContext context,
        [Description("Enter the station id of your azuracast station.")][SlashAutoCompleteProvider<AzuraCastStationsOnlineAutocomplete>] int station,
        [Description("Select the group that has the admin permissions on this station.")] DiscordRole adminGroup,
        [Description("Select a channel to get music requests when a request is not found on the server.")][ChannelTypes(DiscordChannelType.Text)] DiscordChannel requestsChannel,
        [Description("Enable or disable the showing of the playlist in the nowplaying embed.")][SlashChoiceProvider<BooleanEnableDisableStateProvider>] int showPlaylist,
        [Description("Enable or disable the check if server files have been changed. This also enables local file caching.")][SlashChoiceProvider<BooleanEnableDisableStateProvider>] int fileChanges,
        [Description("Select a channel where users are able to upload their own songs to your station.")][ChannelTypes(DiscordChannelType.Text)] DiscordChannel? uploadChannel = null,
        [Description("Enter a custom path where the user uploaded songs are stored. Like /Requests")] string? uploadPath = null,
        [Description("Enter the api key of the new station. This is optional if the admin one has the permission.")][SecretOption] string? apiKey = null,
        [Description("Select the group that has the dj permissions on this station.")] DiscordRole? djGroup = null
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return AddAzuraCastStationCoreAsync(context, context.Guild, station, adminGroup, requestsChannel, showPlaylist, fileChanges, uploadChannel, uploadPath, apiKey, djGroup);
    }

    private async ValueTask AddAzuraCastStationCoreAsync(SlashCommandContext context, DiscordGuild guild, int station, DiscordRole adminGroup, DiscordChannel requestsChannel, int showPlaylist, int fileChanges, DiscordChannel? uploadChannel, string? uploadPath, string? apiKey, DiscordRole? djGroup)
    {
        _logger.CommandRequested(nameof(AddAzuraCastStationAsync), context.User.Username);

        if (adminGroup is null)
        {
            await RefuseAsync(context, GeneralTextConstants.ConfigStationAdminMissing);
            return;
        }

        if (IsEveryone(adminGroup, guild) || IsEveryone(djGroup, guild))
        {
            await RefuseAsync(context, GeneralTextConstants.ConfigRoleEveryone);
            return;
        }

        if (requestsChannel is null)
        {
            await RefuseAsync(context, GeneralTextConstants.ConfigStationRequestChannelMissing);
            return;
        }

        ulong guildId = guild.Id;
        AzuraCastEntity? azuraCast = await ReadInstanceOrRefuseAsync(context, guildId);
        if (azuraCast is null)
            return;

        string? refusal = AzuraCastStationNumberChange.FindNumberRefusal(azuraCast, station);
        if (refusal is not null)
        {
            await RefuseAsync(context, refusal);
            return;
        }

        AzuraCastStationSetup stationSetup = new()
        {
            StationId = station,
            StationAdminGroup = adminGroup.Id,
            RequestsId = requestsChannel.Id,
            ShowPlaylist = showPlaylist is 1,
            FileChanges = fileChanges is 1,
            FileUploadId = uploadChannel?.Id,
            FileUploadPath = uploadPath,
            ApiKey = apiKey,
            StationDjGroup = djGroup?.Id
        };
        if (!await _dbActions.CreateAzuraCastStationAsync(guild.Id, stationSetup))
        {
            await RefuseAsync(context, GeneralTextConstants.ConfigStationNotAdded);
            return;
        }

        await context.DeleteResponseAsync();
        await context.FollowupAsync(GeneralTextConstants.ConfigStationAdded);

        await RunFileChangesCheckAsync(guildId, station);
    }

    [Command("delete-azuracast")]
    [Description("Delete the existing AzuraCast setup.")]
    [ModuleActivatedCheck([AzzyModules.AzuraCast])]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.InstanceAdminGroup])]
    public ValueTask DeleteAzuraCastAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return DeleteAzuraCastCoreAsync(context, context.Guild);
    }

    private async ValueTask DeleteAzuraCastCoreAsync(SlashCommandContext context, DiscordGuild guild)
    {
        _logger.CommandRequested(nameof(DeleteAzuraCastAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id);
        if (azuraCast is null)
            return;

        FileSharedUtils.DeleteFiles(_azuraCastApi.FilePath, string.Create(CultureInfo.InvariantCulture, $"{azuraCast.GuildId}-{azuraCast.Id}-"));
        await _dbActions.DeleteAzuraCastAsync(guild.Id);

        await context.EditResponseAsync(GeneralTextConstants.ConfigInstanceDeleted);
    }

    [Command("delete-azuracast-station")]
    [Description("Delete an existing AzuraCast station.")]
    [ModuleActivatedCheck([AzzyModules.AzuraCast])]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    public ValueTask DeleteAzuraCastStationAsync
    (
        SlashCommandContext context,
        [Description("Choose the station you want to delete.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return DeleteAzuraCastStationCoreAsync(context, context.Guild, station);
    }

    private async ValueTask DeleteAzuraCastStationCoreAsync(SlashCommandContext context, DiscordGuild guild, int station)
    {
        _logger.CommandRequested(nameof(DeleteAzuraCastStationAsync), context.User.Username);

        AzuraCastStationEntity? azuraCastStation = await _dbActions.ReadAzuraCastStationAsync(guild.Id, station, AzuraCastStationIncludes.Instance);
        if (azuraCastStation is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(guild.Id, 0, station);
            await context.EditResponseAsync(GeneralTextConstants.StationNotFound);
            return;
        }

        FileSharedUtils.DeleteFile(Path.Combine(_azuraCastApi.FilePath, string.Create(CultureInfo.InvariantCulture, $"{azuraCastStation.AzuraCast.GuildId}-{azuraCastStation.AzuraCastId}-{azuraCastStation.Id}-{azuraCastStation.StationId}-files.json")));
        await _dbActions.DeleteAzuraCastStationAsync(guild.Id, station);

        await context.EditResponseAsync(GeneralTextConstants.ConfigStationDeleted);
    }

    [Command("modify-azuracast")]
    [Description("Modify the general AzuraCast settings.")]
    [ModuleActivatedCheck([AzzyModules.AzuraCast])]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.InstanceAdminGroup])]
    public ValueTask UpdateAzuraCastAsync
    (
        SlashCommandContext context,
        [Description("Update the base Url, an example: https://demo.azuracast.com/")][SecretOption] Uri? url = null,
        [Description("Update the administrator api key. It's enough when it has the permission to access system info.")][SecretOption] string? apiKey = null,
        [Description("Update the group that has the admin permissions on this instance.")] DiscordRole? instanceAdminGroup = null,
        [Description("Update the channel to get general notifications about your azuracast instance.")][ChannelTypes(DiscordChannelType.Text)] DiscordChannel? notificationsChannel = null,
        [Description("Update the channel to get notifications when your azuracast instance is down.")][ChannelTypes(DiscordChannelType.Text)] DiscordChannel? outagesChannel = null
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return UpdateAzuraCastCoreAsync(context, context.Guild, url, apiKey, instanceAdminGroup, notificationsChannel, outagesChannel);
    }

    private async ValueTask UpdateAzuraCastCoreAsync(SlashCommandContext context, DiscordGuild guild, Uri? url, string? apiKey, DiscordRole? instanceAdminGroup, DiscordChannel? notificationsChannel, DiscordChannel? outagesChannel)
    {
        _logger.CommandRequested(nameof(UpdateAzuraCastAsync), context.User.Username);

        if (url is null && apiKey is null && instanceAdminGroup is null && notificationsChannel is null && outagesChannel is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.ConfigParameterMissing);
            return;
        }

        if (IsEveryone(instanceAdminGroup, guild))
        {
            await RefuseAsync(context, GeneralTextConstants.ConfigRoleEveryone);
            return;
        }

        ulong guildId = guild.Id;
        if (url is not null)
        {
            url = FormattingSharedUtils.SanitizeUri(url);
            if (!await AcceptAddressAsync(context, guildId, url, apiKey))
                return;
        }

        int deletedStationKeys = 0;
        if (url is not null || !string.IsNullOrWhiteSpace(apiKey))
            deletedStationKeys = await _dbActions.UpdateAzuraCastAsync(guildId, url, apiKey);

        if (instanceAdminGroup is not null || notificationsChannel is not null || outagesChannel is not null)
            await _dbActions.UpdateAzuraCastPreferencesAsync(guildId, instanceAdminGroup?.Id, notificationsChannel?.Id, outagesChannel?.Id);

        await context.DeleteResponseAsync();
        await context.FollowupAsync(DescribeInstanceChange(deletedStationKeys));

        CheckNewChannels(guild, [notificationsChannel, outagesChannel]);

        if (url is not null)
        {
            AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guildId, AzuraCastIncludes.Checks | AzuraCastIncludes.Preferences | AzuraCastIncludes.Guild);
            if (azuraCast is null)
            {
                _logger.DatabaseAzuraCastNotFound(guildId);
                return;
            }

            if (azuraCast.Checks.ServerStatus)
                _cronJobManager.RunAzuraStatusPingJob(azuraCast);
        }
    }

    /// <summary>
    /// Refuses a new address without a key and an address that the bot does not connect to, before anything of the command is saved.
    /// </summary>
    /// <returns><see langword="false"/> when the command ends here, with its answer given.</returns>
    private async Task<bool> AcceptAddressAsync(SlashCommandContext context, ulong guildId, Uri url, string? apiKey)
    {
        string? refusal = await FindAddressRefusalAsync(guildId, url, apiKey);
        if (refusal is null)
            return true;

        await RefuseAsync(context, refusal);

        return false;
    }

    /// <summary>
    /// Reads the instance with its stations, or refuses the command when it is gone.
    /// The lookup of the other commands answers in the response, which shows the options here.
    /// </summary>
    private async Task<AzuraCastEntity?> ReadInstanceOrRefuseAsync(SlashCommandContext context, ulong guildId)
    {
        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guildId, AzuraCastIncludes.Preferences | AzuraCastIncludes.Stations);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guildId);
            await RefuseAsync(context, GeneralTextConstants.InstanceNotFound);
        }

        return azuraCast;
    }

    /// <summary>
    /// Answers only the user. The response shows the options of the command to everybody, so it goes.
    /// </summary>
    private static async Task RefuseAsync(SlashCommandContext context, string refusal)
    {
        await context.DeleteResponseAsync();
        await context.FollowupAsync(refusal, ephemeral: true);
    }

    private async Task<string?> FindAddressRefusalAsync(ulong guildId, Uri url, string? apiKey)
    {
        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guildId);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guildId);
            return GeneralTextConstants.InstanceNotFound;
        }

        if (string.IsNullOrWhiteSpace(apiKey) && !azuraCast.HasAddress(url))
            return GeneralTextConstants.ConfigInstanceNewAddressNeedsKey;

        return await FindPrivateHostAsync(url);
    }

    private async Task<string?> FindPrivateHostAsync(Uri url)
    {
        try
        {
            await _privateHostGuard.ResolveAsync(url.IdnHost);
        }
        catch (PrivateHostException exception)
        {
            return DescribePrivateHost(exception);
        }
        catch (SocketException exception)
        {
            // The name has no address at the moment, and the check of the status reports an instance that is down.
            _logger.WebRequestExpectedFailure(HttpMethod.Get, url, exception.Message);
        }

        return null;
    }

    [Command("modify-azuracast-checks")]
    [Description("Modify the automatic checks for your AzuraCast instance.")]
    [ModuleActivatedCheck([AzzyModules.AzuraCast])]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.InstanceAdminGroup])]
    public ValueTask UpdateAzuraCastChecksAsync
    (
        SlashCommandContext context,
        [Description("Enable or disable the automatic check if the AzuraCast instance of your server is down.")][SlashChoiceProvider<BooleanEnableDisableStateProvider>] int serverStatus = 0,
        [Description("Enable or disable the automatic check for AzuraCast updates.")][SlashChoiceProvider<BooleanEnableDisableStateProvider>] int updates = 0,
        [Description("Enable or disable the addition of the changelog to the posted AzuraCast updates.")][SlashChoiceProvider<BooleanEnableDisableStateProvider>] int updatesChangelog = 0
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return UpdateAzuraCastChecksCoreAsync(context, context.Guild, serverStatus, updates, updatesChangelog);
    }

    private async ValueTask UpdateAzuraCastChecksCoreAsync(SlashCommandContext context, DiscordGuild guild, int serverStatus, int updates, int updatesChangelog)
    {
        _logger.CommandRequested(nameof(UpdateAzuraCastChecksAsync), context.User.Username);

        if (serverStatus is 0 && updates is 0 && updatesChangelog is 0)
        {
            await context.EditResponseAsync(GeneralTextConstants.ConfigParameterMissing);
            return;
        }

        bool? enableServerStatus = null;
        bool? enableUpdates = null;
        bool? enableUpdatesChangelog = null;

        if (serverStatus is 1)
        {
            enableServerStatus = true;
        }
        else if (serverStatus is 2)
        {
            enableServerStatus = false;
        }

        if (updates is 1)
        {
            enableUpdates = true;
        }
        else if (updates is 2)
        {
            enableUpdates = false;
        }

        if (updatesChangelog is 1)
        {
            enableUpdatesChangelog = true;
        }
        else if (updatesChangelog is 2)
        {
            enableUpdatesChangelog = false;
        }

        ulong guildId = guild.Id;
        AzuraCastChecksUpdate checksUpdate = new()
        {
            ServerStatus = enableServerStatus,
            Updates = enableUpdates,
            Changelog = enableUpdatesChangelog
        };
        await _dbActions.UpdateAzuraCastChecksAsync(guildId, checksUpdate);

        await context.EditResponseAsync(GeneralTextConstants.ConfigInstanceModifiedChecks);

        if (serverStatus is 1 || updates is 1)
        {
            AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guildId, AzuraCastIncludes.Checks | AzuraCastIncludes.Preferences | AzuraCastIncludes.Guild);
            if (azuraCast is null)
            {
                _logger.DatabaseAzuraCastNotFound(guildId);
                return;
            }

            if (serverStatus is 1)
                _cronJobManager.RunAzuraStatusPingJob(azuraCast);

            if (updates is 1)
                _cronJobManager.RunAzuraCheckUpdatesJob(azuraCast);
        }
    }

    [Command("modify-azuracast-station")]
    [Description("Modify one AzuraCast station you already added.")]
    [ModuleActivatedCheck([AzzyModules.AzuraCast])]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    public ValueTask UpdateAzuraCastStationAsync
    (
        SlashCommandContext context,
        [Description("Choose the station you want to modify.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("Modify the station id. Only for the admins of the instance.")] int? stationId = null,
        [Description("Modify the api key.")][SecretOption] string? apiKey = null,
        [Description("Modify the group that has the admin permissions on this station.")] DiscordRole? adminGroup = null,
        [Description("Modify the group that has the dj permissions on this station.")] DiscordRole? djGroup = null,
        [Description("Modify the channel where users are able to upload their own songs to your station.")][ChannelTypes(DiscordChannelType.Text)] DiscordChannel? uploadChannel = null,
        [Description("Modify the channel to get music requests when a request is not found in the station.")][ChannelTypes(DiscordChannelType.Text)] DiscordChannel? requestsChannel = null,
        [Description("Modify the custom path where the user uploaded songs are stored. Like /Requests")] string? uploadPath = null,
        [Description("Enable or disable the showing of the playlist in the nowplaying embed.")][SlashChoiceProvider<BooleanEnableDisableStateProvider>] int showPlaylist = 0
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));
        ArgumentNullException.ThrowIfNull(context.Member, nameof(context));

        return UpdateAzuraCastStationCoreAsync(context, context.Guild, context.Member, station, stationId, apiKey, adminGroup, djGroup, uploadChannel, requestsChannel, uploadPath, showPlaylist);
    }

    private async ValueTask UpdateAzuraCastStationCoreAsync(SlashCommandContext context, DiscordGuild guild, DiscordMember member, int station, int? stationId, string? apiKey, DiscordRole? adminGroup, DiscordRole? djGroup, DiscordChannel? uploadChannel, DiscordChannel? requestsChannel, string? uploadPath, int showPlaylist)
    {
        _logger.CommandRequested(nameof(UpdateAzuraCastStationAsync), context.User.Username);

        if (stationId is null && apiKey is null && adminGroup is null && djGroup is null && uploadChannel is null && string.IsNullOrWhiteSpace(uploadPath) && requestsChannel is null && showPlaylist is 0)
        {
            await context.EditResponseAsync(GeneralTextConstants.ConfigParameterMissing);
            return;
        }

        if (IsEveryone(adminGroup, guild) || IsEveryone(djGroup, guild))
        {
            await RefuseAsync(context, GeneralTextConstants.ConfigRoleEveryone);
            return;
        }

        // Before every change, so that a refused number leaves the whole station as it was.
        if (stationId is not null && await RefuseStationNumberAsync(context, guild.Id, member, stationId.Value))
            return;

        bool? showPlaylistInEmbed = null;
        if (showPlaylist is 1)
        {
            showPlaylistInEmbed = true;
        }
        else if (showPlaylist is 2)
        {
            showPlaylistInEmbed = false;
        }

        bool changesPreferences = adminGroup is not null || djGroup is not null || uploadChannel is not null || requestsChannel is not null || !string.IsNullOrWhiteSpace(uploadPath) || showPlaylistInEmbed is not null;
        AzuraCastStationUpdate stationUpdate = new() { NewStationId = stationId, ApiKey = apiKey };
        bool isStored = await AzuraCastStationModification.StoreAsync(_dbActions, guild.Id, station, stationUpdate, async number =>
        {
            if (changesPreferences)
                await UpdateStationPreferencesAsync(guild, number, adminGroup, djGroup, uploadChannel, requestsChannel, uploadPath, showPlaylistInEmbed);
        });

        if (!isStored)
        {
            await RefuseAsync(context, GeneralTextConstants.ConfigStationNotModified);
            return;
        }

        bool isStationChanged = stationId is not null || !string.IsNullOrWhiteSpace(apiKey);

        // The response shows the options of the command, so it goes before anything else can end the command.
        await context.DeleteResponseAsync();
        await context.FollowupAsync(GeneralTextConstants.ConfigStationModified);

        if (isStationChanged)
            await RunFileChangesCheckAsync(guild.Id, stationId ?? station);
    }

    private async Task<bool> RefuseStationNumberAsync(SlashCommandContext context, ulong guildId, DiscordMember member, int newNumber)
    {
        AzuraCastEntity? azuraCast = await ReadInstanceOrRefuseAsync(context, guildId);
        if (azuraCast is null)
            return true;

        string? refusal = AzuraCastStationNumberChange.FindRefusal(azuraCast, newNumber, member.Roles.Select(static r => r.Id).ToHashSet());
        if (refusal is null)
            return false;

        await RefuseAsync(context, refusal);

        return true;
    }

    private async Task UpdateStationPreferencesAsync(DiscordGuild guild, int station, DiscordRole? adminGroup, DiscordRole? djGroup, DiscordChannel? uploadChannel, DiscordChannel? requestsChannel, string? uploadPath, bool? showPlaylistInEmbed)
    {
        await _dbActions.UpdateAzuraCastStationPreferencesAsync(guild.Id, station, adminGroup?.Id, djGroup?.Id, uploadChannel?.Id, nowPlayingEmbedChannelId: null, nowPlayingEmbedMessageId: null, requestsChannel?.Id, uploadPath, showPlaylistInEmbed);

        CheckNewChannels(guild, [requestsChannel, uploadChannel]);
    }

    /// <summary>
    /// Checks that the bot can write to the channels that the command names. An option that the user left out is null.
    /// </summary>
    private void CheckNewChannels(DiscordGuild guild, IEnumerable<DiscordChannel?> channels)
    {
        ulong[] channelIds = [.. channels.OfType<DiscordChannel>().Select(static c => c.Id)];
        if (channelIds.Length is not 0)
            _cronJobManager.RunAzzyBotCheckPermissionsJob(guild, channelIds);
    }

    private async Task RunFileChangesCheckAsync(ulong guildId, int station)
    {
        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guildId, AzuraCastIncludes.Preferences | AzuraCastIncludes.Stations | AzuraCastIncludes.Guild);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guildId);
            return;
        }

        AzuraCastStationEntity? azuraCastStation = azuraCast.Stations.FirstOrDefault(s => s.StationId == station);
        if (azuraCastStation is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(guildId, azuraCast.Id, station);
            return;
        }

        if (azuraCast.IsOnline)
            _cronJobManager.RunAzuraCheckFileChangesJob(azuraCastStation);
    }

    [Command("modify-azuracast-station-checks")]
    [Description("Modify the automatic checks inside an AzuraCast station.")]
    [ModuleActivatedCheck([AzzyModules.AzuraCast])]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    public ValueTask UpdateAzuraCastStationChecksAsync
    (
        SlashCommandContext context,
        [Description("Choose the station you want to modify the checks.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("Enable or disable the check if server files have been changed. This also enables local file caching.")][SlashChoiceProvider<BooleanEnableDisableStateProvider>] int fileChanges = 0
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return UpdateAzuraCastStationChecksCoreAsync(context, context.Guild, station, fileChanges);
    }

    private async ValueTask UpdateAzuraCastStationChecksCoreAsync(SlashCommandContext context, DiscordGuild guild, int station, int fileChanges)
    {
        _logger.CommandRequested(nameof(UpdateAzuraCastStationChecksAsync), context.User.Username);

        if (fileChanges is 0)
        {
            await context.EditResponseAsync(GeneralTextConstants.ConfigParameterMissing);
            return;
        }

        bool? enableFileChanges = null;
        if (fileChanges is 1)
        {
            enableFileChanges = true;
        }
        else if (fileChanges is 2)
        {
            enableFileChanges = false;
        }

        AzuraCastStationChecksUpdate checksUpdate = new() { FileChanges = enableFileChanges };
        await _dbActions.UpdateAzuraCastStationChecksAsync(guild.Id, station, checksUpdate);

        await context.EditResponseAsync(GeneralTextConstants.ConfigStationModifiedChecks);

        if (fileChanges is 1)
            await RunFileChangesCheckAsync(guild.Id, station);
    }

    [Command("modify-core")]
    [DiscordAdministratorCheck]
    [Description("Modify the core settings of the bot.")]
    public ValueTask UpdateCoreAsync
    (
        SlashCommandContext context,
        [Description("Select the role that has administrative permissions on the bot.")] DiscordRole? adminRole = null,
        [Description("Select a channel to get administrative notifications about the bot.")][ChannelTypes(DiscordChannelType.Text)] DiscordChannel? adminChannel = null
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return UpdateCoreCoreAsync(context, context.Guild, adminRole, adminChannel);
    }

    private async ValueTask UpdateCoreCoreAsync(SlashCommandContext context, DiscordGuild guild, DiscordRole? adminRole, DiscordChannel? adminChannel)
    {
        _logger.CommandRequested(nameof(UpdateCoreAsync), context.User.Username);

        if (adminRole is null && adminChannel is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.ConfigParameterMissing);
            return;
        }

        if (IsEveryone(adminRole, guild))
        {
            await context.EditResponseAsync(GeneralTextConstants.ConfigRoleEveryone);
            return;
        }

        await _dbActions.UpdateGuildPreferencesAsync(guild.Id, adminRole?.Id, adminChannel?.Id);

        await context.EditResponseAsync(GeneralTextConstants.CoreSettingsModified);

        if (adminChannel is not null)
            _cronJobManager.RunAzzyBotCheckPermissionsJob(guild, [adminChannel.Id]);
    }

    [Command("get-settings")]
    [DiscordAdministratorCheck]
    [Description("Get all configured settings in a direct message.")]
    public ValueTask GetSettingsAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));
        ArgumentNullException.ThrowIfNull(context.Member, nameof(context));

        return GetSettingsCoreAsync(context, context.Guild, context.Member);
    }

    private async ValueTask GetSettingsCoreAsync(SlashCommandContext context, DiscordGuild discordGuild, DiscordMember member)
    {
        _logger.CommandRequested(nameof(GetSettingsAsync), context.User.Username);

        ulong guildId = discordGuild.Id;
        string guildName = discordGuild.Name;
        GuildEntity? guild = await _dbActions.ReadGuildAsync(guildId, GuildIncludes.Everything);
        if (guild is null)
        {
            _logger.DatabaseGuildNotFound(guildId);
            await context.EditResponseAsync(GeneralTextConstants.GuildNotFound);
            return;
        }

        IReadOnlyList<DiscordRole> roles = await discordGuild.GetRolesAsync();
        DiscordRole? adminRole = roles.FirstOrDefault(r => r.Id == guild.Preferences.AdminRoleId);
        DiscordEmbed guildEmbed = EmbedBuilder.BuildGetSettingsGuildEmbed(guildName, guild, $"{adminRole?.Name} ({adminRole?.Id})");

        DiscordMessageBuilder messageBuilder = new();
        messageBuilder.AddEmbeds([guildEmbed]);

        if (guild.AzuraCast is not null)
        {
            AzuraCastEntity azuraCast = guild.AzuraCast;
            DiscordRole? instanceAdminRole = roles.FirstOrDefault(r => r.Id == azuraCast.Preferences.InstanceAdminRoleId);
            DiscordEmbed azuraCastEmbed = EmbedBuilder.BuildGetSettingsAzuraInstanceEmbed(azuraCast, $"{instanceAdminRole?.Name} ({instanceAdminRole?.Id})");

            messageBuilder.AddEmbed(azuraCastEmbed);

            if (azuraCast.IsOnline)
            {
                IEnumerable<DiscordEmbed> azuraCastStationsEmbed = await BuildStationSettingsEmbedsAsync(azuraCast, roles, guildId);

                messageBuilder.AddEmbeds(azuraCastStationsEmbed);
            }
        }

        await member.SendMessageAsync(messageBuilder);

        await context.EditResponseAsync(GeneralTextConstants.ConfigGet);
    }

    private async Task<IEnumerable<DiscordEmbed>> BuildStationSettingsEmbedsAsync(AzuraCastEntity azuraCast, IReadOnlyList<DiscordRole> roles, ulong guildId)
    {
        List<AzzyStationRole> stationRoles = [with(azuraCast.Stations.Count * 2)];
        Dictionary<int, string> stationNames = [with(azuraCast.Stations.Count)];
        Dictionary<int, int> stationRequests = [with(azuraCast.Stations.Count)];
        foreach (AzuraCastStationEntity station in azuraCast.Stations)
        {
            DiscordRole? stationAdminRole = roles.FirstOrDefault(r => r.Id == station.Preferences.StationAdminRoleId);
            DiscordRole? stationDjRole = roles.FirstOrDefault(r => r.Id == station.Preferences.StationDjRoleId);
            AzzyStationRole stationAdminRoleEntry = new()
            {
                Id = stationAdminRole?.Id ?? 0,
                Name = stationAdminRole?.Name ?? "Name not found"
            };
            stationRoles.Add(stationAdminRoleEntry);

            AzzyStationRole stationDjRoleEntry = new()
            {
                Id = stationDjRole?.Id ?? 0,
                Name = stationDjRole?.Name ?? "Name not found"
            };
            stationRoles.Add(stationDjRoleEntry);

            AzuraStation? azuraStation = null;
            try
            {
                (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, station);

                azuraStation = await _azuraCastApi.GetStationAsync(baseUrl, apiKey, station.StationId);
            }
            catch (HttpRequestException)
            {
                _cronJobManager.RunAzuraStatusPingJob(azuraCast);
                break;
            }
            catch (InvalidOperationException)
            {
                // This can happen when the permissions are not sufficient to access the station.
                string errorMessage = string.Create(CultureConstants.UserText, $"I can't access the **station** ({station.StationId}) endpoint.\n{_azuraCastApi.AzuraCastPermissionsWiki} Maybe also check if the API key is valid.");
                await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, errorMessage);
                continue;
            }

            string stationName = azuraStation?.Name ?? "Station unaccessible.";
            if (azuraStation is null)
            {
                string errorMessage = string.Create(CultureConstants.UserText, $"I don't have the permission to access the **station** ({station.StationId}) endpoint.\n{_azuraCastApi.AzuraCastPermissionsWiki}");
                await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, errorMessage);
            }

            stationNames.Add(station.Id, stationName);

            int stationBotRequests = await _dbActions.ReadAzuraCastStationRequestsCountAsync(guildId, station.StationId);
            stationRequests.Add(station.Id, stationBotRequests);
        }

        return EmbedBuilder.BuildGetSettingsAzuraStationsEmbed(azuraCast, stationRoles, stationNames, stationRequests);
    }

    [Command("reset-settings")]
    [DiscordAdministratorCheck]
    [Description("Reset all of your settings, you have to reconfigure everything again.")]
    public ValueTask ResetSettingsAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return ResetSettingsCoreAsync(context, context.Guild);
    }

    private async ValueTask ResetSettingsCoreAsync(SlashCommandContext context, DiscordGuild guild)
    {
        _logger.CommandRequested(nameof(ResetSettingsAsync), context.User.Username);

        DiscordButtonComponent button = new(DiscordButtonStyle.Danger, string.Create(CultureInfo.InvariantCulture, $"reset_settings_{context.User.Id}_{_timeProvider.GetLocalNow():yyyy-MM-dd_HH-mm-ss-fffffff}"), "Confirm reset.");
        DiscordMessageBuilder messageBuilder = new();
        messageBuilder.AddActionRowComponent(button);
        messageBuilder.WithContent("Are you sure you want to reset all of your settings?");

        DiscordMessage message = await context.EditResponseAsync(messageBuilder);
        InteractivityResult<ComponentInteractionCreatedEventArgs> result = await message.WaitForButtonAsync(context.User, TimeSpan.FromMinutes(1));
        if (result.TimedOut)
        {
            await context.EditResponseAsync("You haven't confirmed the reset within the timespan. Settings remain unchanged.");
            return;
        }

        await _dbActions.DeleteGuildAsync(guild.Id);
        await _dbActions.CreateGuildAsync(guild.Id);

        await context.EditResponseAsync(GeneralTextConstants.ConfigReset);
    }
}
