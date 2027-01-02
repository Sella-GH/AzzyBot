using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics.CodeAnalysis;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Net.Sockets;
using System.Threading.Tasks;

using AzzyBot.Bot.Commands.Autocompletes;
using AzzyBot.Bot.Commands.Checks;
using AzzyBot.Bot.Commands.Choices;
using AzzyBot.Bot.Enums;
using AzzyBot.Bot.Exceptions;
using AzzyBot.Bot.Helpers;
using AzzyBot.Bot.Logging;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Resources;
using AzzyBot.Bot.Services.Interfaces;
using AzzyBot.Bot.Services.Modules.Interfaces;
using AzzyBot.Bot.Structs;
using AzzyBot.Bot.Utilities;
using AzzyBot.Core.Utilities;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging;
using AzzyBot.Data.Services.Interfaces;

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

namespace AzzyBot.Bot.Commands;

[SuppressMessage("Design", "CA1034:Nested types should not be visible", Justification = "DSharpPlus best practice")]
public sealed class ConfigCommands
{
    [Command("config"), RequireGuild, RequirePermissions(botPermissions: [], userPermissions: [DiscordPermission.Administrator]), ModuleActivatedCheck([AzzyModules.LegalTerms])]
    public sealed class ConfigGroup(ILogger<ConfigGroup> logger, IAzuraCastApiService azuraCastApi, ICronJobManager cronJobManager, IDbActions dbActions, IDiscordBotService botService, IPrivateHostGuard privateHostGuard)
    {
        private readonly ILogger<ConfigGroup> _logger = logger;
        private readonly IAzuraCastApiService _azuraCastApi = azuraCastApi;
        private readonly ICronJobManager _cronJobManager = cronJobManager;
        private readonly IDbActions _dbActions = dbActions;
        private readonly IDiscordBotService _botService = botService;
        private readonly IPrivateHostGuard _privateHostGuard = privateHostGuard;

        [SuppressMessage("Design", "CA1031:Do not catch general exception types", Justification = "This is just a hard check.")]
        [Command("add-azuracast"), Description("Add an AzuraCast instance to your server. This is a requirement to use the features."), AdministratorCheck]
        public async ValueTask AddAzuraCastAsync
        (
            SlashCommandContext context,
            [Description("Set the base Url, an example: https://demo.azuracast.com/")] Uri url,
            [Description("Add an administrator api key. It's enough when it has the permission to access system information.")] string apiKey,
            [Description("Select the group that has the admin permissions on this instance.")] DiscordRole instanceAdminGroup,
            [Description("Select a channel to get general notifications about your azuracast installation."), ChannelTypes(DiscordChannelType.Text)] DiscordChannel notificationChannel,
            [Description("Select a channel to get notifications when your azuracast installation is down."), ChannelTypes(DiscordChannelType.Text)] DiscordChannel outagesChannel,
            [Description("Enable or disable the automatic check if the AzuraCast instance of your server is down."), SlashChoiceProvider<BooleanEnableDisableStateProvider>] int serverStatus,
            [Description("Enable or disable the automatic check for AzuraCast updates."), SlashChoiceProvider<BooleanEnableDisableStateProvider>] int updates,
            [Description("Enable or disable the addition of the changelog to the posted AzuraCast updates."), SlashChoiceProvider<BooleanEnableDisableStateProvider>] int updatesChangelog
        )
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Guild);

            _logger.CommandRequested(nameof(AddAzuraCastAsync), context.User.Username);

            if (url is null)
            {
                await context.DeleteResponseAsync();
                await context.FollowupAsync(GeneralStrings.ConfigInstanceUrlMissing, ephemeral: true);
                return;
            }

            if (instanceAdminGroup is null)
            {
                await context.DeleteResponseAsync();
                await context.FollowupAsync(GeneralStrings.ConfigInstanceAdminMissing, ephemeral: true);
                return;
            }

            if (notificationChannel is null)
            {
                await context.DeleteResponseAsync();
                await context.FollowupAsync(GeneralStrings.ConfigInstanceNotificationChannelMissing, ephemeral: true);
                return;
            }

            if (outagesChannel is null)
            {
                await context.DeleteResponseAsync();
                await context.FollowupAsync(GeneralStrings.ConfigInstanceOutageChannelMissing, ephemeral: true);
                return;
            }

            ulong guildId = context.Guild.Id;
            GuildEntity? guild = await _dbActions.ReadGuildAsync(guildId, loadEverything: true);
            if (guild is null)
            {
                _logger.DatabaseGuildNotFound(guildId);
                await context.DeleteResponseAsync();
                await context.FollowupAsync(GeneralStrings.GuildNotFound, ephemeral: true);
                return;
            }

            if (!guild.ConfigSet)
            {
                await context.DeleteResponseAsync();
                await context.FollowupAsync(GeneralStrings.CoreSettingsMissing, ephemeral: true);
                return;
            }

            AzuraCastEntity? dAzuraCast = guild.AzuraCast;
            if (dAzuraCast is not null)
            {
                await context.DeleteResponseAsync();
                await context.FollowupAsync(GeneralStrings.ConfigInstanceAlreadyExists, ephemeral: true);
                return;
            }

            Uri sanitizedUri = Misc.SanitizeUri(url);
            AzuraStatusModel? status = null;
            PrivateHostException? refusal = null;
            try
            {
                status = await _azuraCastApi.GetInstanceStatusAsync(sanitizedUri);
            }
            catch (Exception ex)
            {
                // Only log the exceptions here, we want to check if the instance is reachable
                _logger.WebRequestExpectedFailure(HttpMethod.Get, sanitizedUri, ex.Message);
                refusal = PrivateHostException.Find(ex);
            }

            if (refusal is not null)
            {
                await context.DeleteResponseAsync();
                await context.FollowupAsync(GeneralStrings.ConfigInstancePrivateHost.Replace("{HOST}", refusal.Host, StringComparison.OrdinalIgnoreCase), ephemeral: true);
                return;
            }

            if (status is null)
            {
                await context.DeleteResponseAsync();
                await context.FollowupAsync(GeneralStrings.ConfigInstanceUnreachable.Replace("{URL}", sanitizedUri.OriginalString, StringComparison.OrdinalIgnoreCase), ephemeral: true);
                return;
            }

            await _dbActions.CreateAzuraCastAsync(guildId, sanitizedUri, apiKey, instanceAdminGroup.Id, notificationChannel.Id, outagesChannel.Id, serverStatus is 1, updates is 1, updatesChangelog is 1);

            await context.DeleteResponseAsync();
            await context.FollowupAsync(GeneralStrings.ConfigInstanceAdded);

            dAzuraCast = await _dbActions.ReadAzuraCastAsync(guildId, loadChecks: true, loadPrefs: true, loadGuild: true);
            if (dAzuraCast is null)
            {
                _logger.DatabaseAzuraCastNotFound(guildId);
                return;
            }

            _cronJobManager.RunAzzyBotCheckPermissionsJob(context.Guild, [notificationChannel.Id, outagesChannel.Id]);
            if (dAzuraCast.Checks.ServerStatus)
                _cronJobManager.RunAzuraStatusPingJob(dAzuraCast);
        }

        [Command("add-azuracast-station"), Description("Add an AzuraCast station to your instance."), ModuleActivatedCheck([AzzyModules.AzuraCast]), AzuraCastDiscordPermCheck([AzuraCastDiscordPerm.InstanceAdminGroup])]
        public async ValueTask AddAzuraCastStationAsync
        (
            SlashCommandContext context,
            [Description("Enter the station id of your azuracast station."), SlashAutoCompleteProvider<AzuraCastStationsOnlineAutocomplete>] int station,
            [Description("Select the group that has the admin permissions on this station.")] DiscordRole adminGroup,
            [Description("Select a channel to get music requests when a request is not found on the server."), ChannelTypes(DiscordChannelType.Text)] DiscordChannel requestsChannel,
            [Description("Enable or disable the showing of the playlist in the nowplaying embed."), SlashChoiceProvider<BooleanEnableDisableStateProvider>] int showPlaylist,
            [Description("Enable or disable the check if server files have been changed. This also enables local file caching."), SlashChoiceProvider<BooleanEnableDisableStateProvider>] int fileChanges,
            [Description("Select a channel where users are able to upload their own songs to your station."), ChannelTypes(DiscordChannelType.Text)] DiscordChannel? uploadChannel = null,
            [Description("Enter a custom path where the user uploaded songs are stored. Like /Requests")] string? uploadPath = null,
            [Description("Enter the api key of the new station. This is optional if the admin one has the permission.")] string? apiKey = null,
            [Description("Select the group that has the dj permissions on this station.")] DiscordRole? djGroup = null
        )
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Guild);

            _logger.CommandRequested(nameof(AddAzuraCastStationAsync), context.User.Username);

            if (adminGroup is null)
            {
                await context.DeleteResponseAsync();
                await context.FollowupAsync(GeneralStrings.ConfigStationAdminMissing);
                return;
            }

            if (requestsChannel is null)
            {
                await context.DeleteResponseAsync();
                await context.FollowupAsync(GeneralStrings.ConfigStationRequestChannelMissing);
                return;
            }

            ulong guildId = context.Guild.Id;

            await _dbActions.CreateAzuraCastStationAsync(context.Guild.Id, station, adminGroup.Id, requestsChannel.Id, showPlaylist is 1, fileChanges is 1, uploadChannel?.Id, uploadPath, apiKey, djGroup?.Id);

            await context.DeleteResponseAsync();
            await context.FollowupAsync(GeneralStrings.ConfigStationAdded);

            AzuraCastEntity? dAzuraCast = await _dbActions.ReadAzuraCastAsync(guildId, loadPrefs: true, loadStations: true, loadGuild: true);
            if (dAzuraCast is null)
            {
                _logger.DatabaseAzuraCastNotFound(guildId);
                return;
            }

            AzuraCastStationEntity? dStation = dAzuraCast.Stations.FirstOrDefault(s => s.StationId == station);
            if (dStation is null)
            {
                _logger.DatabaseAzuraCastStationNotFound(guildId, dAzuraCast.Id, station);
                return;
            }

            if (dAzuraCast.IsOnline)
                _cronJobManager.RunAzuraCheckFileChangesJob(dStation);
        }

        [Command("delete-azuracast"), Description("Delete the existing AzuraCast setup."), ModuleActivatedCheck([AzzyModules.AzuraCast]), AzuraCastDiscordPermCheck([AzuraCastDiscordPerm.InstanceAdminGroup])]
        public async ValueTask DeleteAzuraCastAsync(SlashCommandContext context)
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Guild);

            _logger.CommandRequested(nameof(DeleteAzuraCastAsync), context.User.Username);

            AzuraCastEntity? ac = await _dbActions.ReadAzuraCastAsync(context.Guild.Id);
            if (ac is null)
            {
                _logger.DatabaseAzuraCastNotFound(context.Guild.Id);
                await context.EditResponseAsync(GeneralStrings.InstanceNotFound);
                return;
            }

            FileOperations.DeleteFiles(_azuraCastApi.FilePath, $"{ac.GuildId}-{ac.Id}-");
            await _dbActions.DeleteAzuraCastAsync(context.Guild.Id);

            await context.EditResponseAsync(GeneralStrings.ConfigInstanceDeleted);
        }

        [Command("delete-azuracast-station"), Description("Delete an existing AzuraCast station."), ModuleActivatedCheck([AzzyModules.AzuraCast]), AzuraCastDiscordPermCheck([AzuraCastDiscordPerm.StationAdminGroup, AzuraCastDiscordPerm.InstanceAdminGroup])]
        public async ValueTask DeleteAzuraCastStationAsync
        (
            SlashCommandContext context,
            [Description("Choose the station you want to delete."), SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station
        )
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Guild);

            _logger.CommandRequested(nameof(DeleteAzuraCastStationAsync), context.User.Username);

            AzuraCastStationEntity? acStation = await _dbActions.ReadAzuraCastStationAsync(context.Guild.Id, station, loadAzuraCast: true);
            if (acStation is null)
            {
                _logger.DatabaseAzuraCastStationNotFound(context.Guild.Id, 0, station);
                await context.EditResponseAsync(GeneralStrings.StationNotFound);
                return;
            }

            FileOperations.DeleteFile(Path.Combine(_azuraCastApi.FilePath, $"{acStation.AzuraCast.GuildId}-{acStation.AzuraCastId}-{acStation.Id}-{acStation.StationId}-files.json"));
            await _dbActions.DeleteAzuraCastStationAsync(context.Guild.Id, station);

            await context.EditResponseAsync(GeneralStrings.ConfigStationDeleted);
        }

        [Command("modify-azuracast"), Description("Modify the general AzuraCast settings."), ModuleActivatedCheck([AzzyModules.AzuraCast]), AzuraCastDiscordPermCheck([AzuraCastDiscordPerm.InstanceAdminGroup])]
        public async ValueTask UpdateAzuraCastAsync
        (
            SlashCommandContext context,
            [Description("Update the base Url, an example: https://demo.azuracast.com/")] Uri? url = null,
            [Description("Update the administrator api key. It's enough when it has the permission to access system info.")] string? apiKey = null,
            [Description("Update the group that has the admin permissions on this instance.")] DiscordRole? instanceAdminGroup = null,
            [Description("Update the channel to get general notifications about your azuracast instance."), ChannelTypes(DiscordChannelType.Text)] DiscordChannel? notificationsChannel = null,
            [Description("Update the channel to get notifications when your azuracast instance is down."), ChannelTypes(DiscordChannelType.Text)] DiscordChannel? outagesChannel = null
        )
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Guild);

            _logger.CommandRequested(nameof(UpdateAzuraCastAsync), context.User.Username);

            if (url is null && apiKey is null && instanceAdminGroup is null && notificationsChannel is null && outagesChannel is null)
            {
                await context.EditResponseAsync(GeneralStrings.ConfigParameterMissing);
                return;
            }

            ulong guildId = context.Guild.Id;
            if (url is not null)
            {
                url = Misc.SanitizeUri(url);

                AzuraCastEntity? storedAzuraCast = await _dbActions.ReadAzuraCastAsync(guildId);
                if (storedAzuraCast is null)
                {
                    _logger.DatabaseAzuraCastNotFound(guildId);
                    await context.DeleteResponseAsync();
                    await context.FollowupAsync(GeneralStrings.InstanceNotFound, ephemeral: true);
                    return;
                }

                if (string.IsNullOrWhiteSpace(apiKey) && !Misc.HaveSameAddress(new(Crypto.Decrypt(storedAzuraCast.BaseUrl)), url))
                {
                    await context.DeleteResponseAsync();
                    await context.FollowupAsync(GeneralStrings.ConfigInstanceNewAddressNeedsKey, ephemeral: true);
                    return;
                }

                PrivateHostException? refusal = await FindRefusalAsync(url);
                if (refusal is not null)
                {
                    await context.DeleteResponseAsync();
                    await context.FollowupAsync(GeneralStrings.ConfigInstancePrivateHost.Replace("{HOST}", refusal.Host, StringComparison.OrdinalIgnoreCase), ephemeral: true);
                    return;
                }
            }

            int deletedStationKeys = 0;
            if (url is not null || !string.IsNullOrWhiteSpace(apiKey))
                deletedStationKeys = await _dbActions.UpdateAzuraCastAsync(guildId, url, apiKey);

            if (instanceAdminGroup is not null || notificationsChannel is not null || outagesChannel is not null)
                await _dbActions.UpdateAzuraCastPreferencesAsync(guildId, instanceAdminGroup?.Id, notificationsChannel?.Id, outagesChannel?.Id);

            await context.DeleteResponseAsync();
            await context.FollowupAsync((deletedStationKeys is 0) ? GeneralStrings.ConfigInstanceModified : $"{GeneralStrings.ConfigInstanceModified}\n{GeneralStrings.ConfigInstanceNewAddressStationKeysDeleted}");

            if (notificationsChannel is not null || outagesChannel is not null)
            {
                ulong[] channels = new ulong[2];
                if (notificationsChannel is not null)
                    channels[0] = notificationsChannel.Id;

                if (outagesChannel is not null && channels.Length > 1)
                {
                    channels[1] = outagesChannel.Id;
                }
                else if (outagesChannel is not null)
                {
                    channels[0] = outagesChannel.Id;
                }

                _cronJobManager.RunAzzyBotCheckPermissionsJob(context.Guild, [.. channels]);
            }

            if (url is not null)
            {
                AzuraCastEntity? dAzuraCast = await _dbActions.ReadAzuraCastAsync(guildId, loadPrefs: true, loadGuild: true);
                if (dAzuraCast is null)
                {
                    _logger.DatabaseAzuraCastNotFound(guildId);
                    return;
                }

                if (dAzuraCast.Checks.ServerStatus)
                    _cronJobManager.RunAzuraStatusPingJob(dAzuraCast);
            }
        }

        [Command("modify-azuracast-checks"), Description("Modify the automatic checks for your AzuraCast instance."), ModuleActivatedCheck([AzzyModules.AzuraCast]), AzuraCastDiscordPermCheck([AzuraCastDiscordPerm.InstanceAdminGroup])]
        public async ValueTask UpdateAzuraCastChecksAsync
        (
            SlashCommandContext context,
            [Description("Enable or disable the automatic check if the AzuraCast instance of your server is down."), SlashChoiceProvider<BooleanEnableDisableStateProvider>] int serverStatus = 0,
            [Description("Enable or disable the automatic check for AzuraCast updates."), SlashChoiceProvider<BooleanEnableDisableStateProvider>] int updates = 0,
            [Description("Enable or disable the addition of the changelog to the posted AzuraCast updates."), SlashChoiceProvider<BooleanEnableDisableStateProvider>] int updatesChangelog = 0
        )
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Guild);

            _logger.CommandRequested(nameof(UpdateAzuraCastChecksAsync), context.User.Username);

            if (serverStatus is 0 && updates is 0 && updatesChangelog is 0)
            {
                await context.EditResponseAsync(GeneralStrings.ConfigParameterMissing);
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

            ulong guildId = context.Guild.Id;
            await _dbActions.UpdateAzuraCastChecksAsync(guildId, enableServerStatus, enableUpdates, enableUpdatesChangelog);

            await context.EditResponseAsync(GeneralStrings.ConfigInstanceModifiedChecks);

            if (serverStatus is 1 || updates is 1)
            {
                AzuraCastEntity? dAzuraCast = await _dbActions.ReadAzuraCastAsync(guildId, loadChecks: true, loadPrefs: true, loadGuild: true);
                if (dAzuraCast is null)
                {
                    _logger.DatabaseAzuraCastNotFound(guildId);
                    return;
                }

                if (serverStatus is 1)
                    _cronJobManager.RunAzuraStatusPingJob(dAzuraCast);

                if (updates is 1)
                    _cronJobManager.RunAzuraCheckUpdatesJob(dAzuraCast);
            }
        }

        [Command("modify-azuracast-station"), Description("Modify one AzuraCast station you already added."), ModuleActivatedCheck([AzzyModules.AzuraCast]), AzuraCastDiscordPermCheck([AzuraCastDiscordPerm.StationAdminGroup, AzuraCastDiscordPerm.InstanceAdminGroup])]
        public async ValueTask UpdateAzuraCastStationAsync
        (
            SlashCommandContext context,
            [Description("Choose the station you want to modify."), SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
            [Description("Modify the station id.")] int? stationId = null,
            [Description("Modify the api key.")] string? apiKey = null,
            [Description("Modify the group that has the admin permissions on this station.")] DiscordRole? adminGroup = null,
            [Description("Modify the group that has the dj permissions on this station.")] DiscordRole? djGroup = null,
            [Description("Modify the channel where users are able to upload their own songs to your station."), ChannelTypes(DiscordChannelType.Text)] DiscordChannel? uploadChannel = null,
            [Description("Modify the channel to get music requests when a request is not found in the station."), ChannelTypes(DiscordChannelType.Text)] DiscordChannel? requestsChannel = null,
            [Description("Modify the custom path where the user uploaded songs are stored. Like /Requests")] string? uploadPath = null,
            [Description("Enable or disable the showing of the playlist in the nowplaying embed."), SlashChoiceProvider<BooleanEnableDisableStateProvider>] int showPlaylist = 0
        )
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Guild);

            _logger.CommandRequested(nameof(UpdateAzuraCastStationAsync), context.User.Username);

            if (stationId is null && apiKey is null && adminGroup is null && djGroup is null && uploadChannel is null && string.IsNullOrWhiteSpace(uploadPath) && requestsChannel is null && showPlaylist is 0)
            {
                await context.EditResponseAsync(GeneralStrings.ConfigParameterMissing);
                return;
            }

            bool? showPlaylistInEmbed = null;
            if (showPlaylist is 1)
            {
                showPlaylistInEmbed = true;
            }
            else if (showPlaylist is 2)
            {
                showPlaylistInEmbed = false;
            }

            if (adminGroup is not null || djGroup is not null || uploadChannel is not null || requestsChannel is not null || !string.IsNullOrWhiteSpace(uploadPath) || showPlaylistInEmbed is not null)
            {
                await _dbActions.UpdateAzuraCastStationPreferencesAsync(context.Guild.Id, station, adminGroup?.Id, djGroup?.Id, uploadChannel?.Id, null, null, requestsChannel?.Id, uploadPath, showPlaylistInEmbed);

                List<ulong> channels = new(2);
                if (requestsChannel is not null)
                    channels.Add(requestsChannel.Id);

                if (uploadChannel is not null)
                    channels.Add(uploadChannel.Id);

                if (channels.Count is not 0)
                    _cronJobManager.RunAzzyBotCheckPermissionsJob(context.Guild, [.. channels]);
            }

            ulong guildId = context.Guild.Id;
            bool stationChanged = stationId.HasValue || !string.IsNullOrWhiteSpace(apiKey);
            if (stationChanged)
                await _dbActions.UpdateAzuraCastStationAsync(guildId, station, stationId, apiKey);

            // The response shows the options of the command, so it goes before anything else can end the command
            await context.DeleteResponseAsync();
            await context.FollowupAsync(GeneralStrings.ConfigStationModified);

            if (!stationChanged)
                return;

            AzuraCastEntity? dAzuraCast = await _dbActions.ReadAzuraCastAsync(guildId, loadPrefs: true, loadStations: true, loadGuild: true);
            if (dAzuraCast is null)
            {
                _logger.DatabaseAzuraCastNotFound(guildId);
                return;
            }

            int currentStation = stationId ?? station;
            AzuraCastStationEntity? dStation = dAzuraCast.Stations.FirstOrDefault(s => s.StationId == currentStation);
            if (dStation is null)
            {
                _logger.DatabaseAzuraCastStationNotFound(guildId, dAzuraCast.Id, currentStation);
                return;
            }

            if (dAzuraCast.IsOnline)
                _cronJobManager.RunAzuraCheckFileChangesJob(dStation);
        }

        [Command("modify-azuracast-station-checks"), Description("Modify the automatic checks inside an AzuraCast station."), ModuleActivatedCheck([AzzyModules.AzuraCast]), AzuraCastDiscordPermCheck([AzuraCastDiscordPerm.StationAdminGroup, AzuraCastDiscordPerm.InstanceAdminGroup])]
        public async ValueTask UpdateAzuraCastStationChecksAsync
        (
            SlashCommandContext context,
            [Description("Choose the station you want to modify the checks."), SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
            [Description("Enable or disable the check if server files have been changed. This also enables local file caching."), SlashChoiceProvider<BooleanEnableDisableStateProvider>] int fileChanges = 0
        )
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Guild);

            _logger.CommandRequested(nameof(UpdateAzuraCastStationChecksAsync), context.User.Username);

            if (fileChanges is 0)
            {
                await context.EditResponseAsync(GeneralStrings.ConfigParameterMissing);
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

            await _dbActions.UpdateAzuraCastStationChecksAsync(context.Guild.Id, station, enableFileChanges);

            await context.EditResponseAsync(GeneralStrings.ConfigStationModifiedChecks);

            if (fileChanges is 1)
            {
                ulong guildId = context.Guild.Id;
                AzuraCastEntity? dAzuraCast = await _dbActions.ReadAzuraCastAsync(guildId, loadPrefs: true, loadStations: true, loadGuild: true);
                if (dAzuraCast is null)
                {
                    _logger.DatabaseAzuraCastNotFound(guildId);
                    return;
                }

                AzuraCastStationEntity? dStation = dAzuraCast.Stations.FirstOrDefault(s => s.StationId == station);
                if (dStation is null)
                {
                    _logger.DatabaseAzuraCastStationNotFound(guildId, dAzuraCast.Id, station);
                    return;
                }

                if (dAzuraCast.IsOnline)
                    _cronJobManager.RunAzuraCheckFileChangesJob(dStation);
            }
        }

        [Command("modify-core"), Description("Modify the core settings of the bot."), AdministratorCheck]
        public async ValueTask UpdateCoreAsync
        (
            SlashCommandContext context,
            [Description("Select the role that has administrative permissions on the bot.")] DiscordRole? adminRole = null,
            [Description("Select a channel to get administrative notifications about the bot."), ChannelTypes(DiscordChannelType.Text)] DiscordChannel? adminChannel = null
        )
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Guild);

            _logger.CommandRequested(nameof(UpdateCoreAsync), context.User.Username);

            if (adminRole is null && adminChannel is null)
            {
                await context.EditResponseAsync(GeneralStrings.ConfigParameterMissing);
                return;
            }

            await _dbActions.UpdateGuildPreferencesAsync(context.Guild.Id, adminRole?.Id, adminChannel?.Id);

            await context.EditResponseAsync(GeneralStrings.CoreSettingsModified);

            if (adminChannel is not null)
                _cronJobManager.RunAzzyBotCheckPermissionsJob(context.Guild, [adminChannel.Id]);
        }

        [Command("get-settings"), Description("Get all configured settings in a direct message."), AdministratorCheck]
        public async ValueTask GetSettingsAsync(SlashCommandContext context)
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Guild);
            ArgumentNullException.ThrowIfNull(context.Member);

            _logger.CommandRequested(nameof(GetSettingsAsync), context.User.Username);

            ulong guildId = context.Guild.Id;
            string guildName = context.Guild.Name;
            DiscordMember member = context.Member;
            GuildEntity? guild = await _dbActions.ReadGuildAsync(guildId, loadEverything: true);
            if (guild is null)
            {
                _logger.DatabaseGuildNotFound(guildId);
                await context.EditResponseAsync(GeneralStrings.GuildNotFound);
                return;
            }

            IReadOnlyList<DiscordRole> roles = await context.Guild.GetRolesAsync();
            DiscordRole? adminRole = roles.FirstOrDefault(r => r.Id == guild.Preferences.AdminRoleId);
            DiscordEmbed guildEmbed = EmbedBuilder.BuildGetSettingsGuildEmbed(guildName, guild, $"{adminRole?.Name} ({adminRole?.Id})");

            DiscordMessageBuilder messageBuilder = new();
            messageBuilder.AddEmbeds([guildEmbed]);

            if (guild.AzuraCast is not null)
            {
                AzuraCastEntity ac = guild.AzuraCast;
                DiscordRole? instanceAdminRole = roles.FirstOrDefault(r => r.Id == ac.Preferences.InstanceAdminRoleId);
                DiscordEmbed azuraCastEmbed = EmbedBuilder.BuildGetSettingsAzuraInstanceEmbed(ac, $"{instanceAdminRole?.Name} ({instanceAdminRole?.Id})");

                messageBuilder.AddEmbed(azuraCastEmbed);

                if (ac.IsOnline)
                {
                    List<AzzyStationRoleStruct> stationRoles = new(ac.Stations.Count * 2);
                    Dictionary<int, string> stationNames = new(ac.Stations.Count);
                    Dictionary<int, int> stationRequests = new(ac.Stations.Count);
                    foreach (AzuraCastStationEntity station in ac.Stations)
                    {
                        DiscordRole? stationAdminRole = roles.FirstOrDefault(r => r.Id == station.Preferences.StationAdminRoleId);
                        DiscordRole? stationDjRole = roles.FirstOrDefault(r => r.Id == station.Preferences.StationDjRoleId);
                        AzzyStationRoleStruct stationAdminStruct = new()
                        {
                            Id = stationAdminRole?.Id ?? 0,
                            Name = stationAdminRole?.Name ?? "Name not found"
                        };
                        stationRoles.Add(stationAdminStruct);

                        AzzyStationRoleStruct stationDjStruct = new()
                        {
                            Id = stationDjRole?.Id ?? 0,
                            Name = stationDjRole?.Name ?? "Name not found"
                        };
                        stationRoles.Add(stationDjStruct);

                        AzuraStationModel? stationModel = null;
                        try
                        {
                            Uri baseUrl = new(Crypto.Decrypt(ac.BaseUrl));
                            string apiKey = (string.IsNullOrEmpty(station.ApiKey)) ? Crypto.Decrypt(ac.AdminApiKey) : Crypto.Decrypt(station.ApiKey);

                            stationModel = await _azuraCastApi.GetStationAsync(baseUrl, apiKey, station.StationId);
                        }
                        catch (HttpRequestException)
                        {
                            _cronJobManager.RunAzuraStatusPingJob(ac);
                            break;
                        }
                        catch (InvalidOperationException)
                        {
                            // This can happen when the permissions are not sufficient to access the station
                            await _botService.SendMessageAsync(guild.AzuraCast.Preferences.NotificationChannelId, $"I can't access the **station** ({station.StationId}) endpoint.\n{_azuraCastApi.AzuraCastPermissionsWiki} Maybe also check if the API key is valid.");
                            continue;
                        }

                        string stationName = stationModel?.Name ?? "Station unaccessible.";
                        if (stationModel is null)
                            await _botService.SendMessageAsync(guild.AzuraCast.Preferences.NotificationChannelId, $"I don't have the permission to access the **station** ({station.StationId}) endpoint.\n{_azuraCastApi.AzuraCastPermissionsWiki}");

                        stationNames.Add(station.Id, stationName);

                        int stationBotRequests = await _dbActions.ReadAzuraCastStationRequestsCountAsync(guildId, station.StationId);
                        stationRequests.Add(station.Id, stationBotRequests);
                    }

                    IEnumerable<DiscordEmbed> azuraCastStationsEmbed = EmbedBuilder.BuildGetSettingsAzuraStationsEmbed(ac, stationRoles, stationNames, stationRequests);

                    messageBuilder.AddEmbeds(azuraCastStationsEmbed);
                }
            }

            await member.SendMessageAsync(messageBuilder);

            await context.EditResponseAsync(GeneralStrings.ConfigGet);
        }

        [Command("reset-settings"), Description("Reset all of your settings, you have to reconfigure everything again."), AdministratorCheck]
        public async ValueTask ResetSettingsAsync(SlashCommandContext context)
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Guild);

            _logger.CommandRequested(nameof(ResetSettingsAsync), context.User.Username);

            DiscordButtonComponent button = new(DiscordButtonStyle.Danger, $"reset_settings_{context.User.Id}_{DateTimeOffset.Now:yyyy-MM-dd_HH-mm-ss-fffffff}", "Confirm reset.");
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

            // Discord shows the click as failed without an answer of its own
            await result.Result.Interaction.CreateResponseAsync(DiscordInteractionResponseType.DeferredMessageUpdate);

            await _dbActions.DeleteGuildAsync(context.Guild.Id);
            await _dbActions.CreateGuildAsync(context.Guild.Id);

            await context.EditResponseAsync(GeneralStrings.ConfigReset);
        }

        private async Task<PrivateHostException?> FindRefusalAsync(Uri url)
        {
            try
            {
                await _privateHostGuard.ResolveAsync(url.IdnHost);
                return null;
            }
            catch (PrivateHostException ex)
            {
                return ex;
            }
            catch (SocketException ex)
            {
                // The name has no address at the moment, and the check of the status reports an instance that is down
                _logger.WebRequestExpectedFailure(HttpMethod.Get, url, ex.Message);
                return null;
            }
        }
    }

    [Command("legals"), RequireGuild, RequirePermissions(botPermissions: [], userPermissions: [DiscordPermission.Administrator])]
    public sealed class LegalsGroup(ILogger<LegalsGroup> logger, IDbActions dbActions)
    {
        private readonly ILogger<LegalsGroup> _logger = logger;
        private readonly IDbActions _dbActions = dbActions;

        [Command("accept-legals"), Description("Provides you the links and guides you through the steps how to accept the legal conditions."), AdministratorCheck]
        public async ValueTask AcceptLegalsAsync(SlashCommandContext context)
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Guild);

            _logger.CommandRequested(nameof(AcceptLegalsAsync), context.User.Username);

            GuildEntity? guild = await _dbActions.ReadGuildAsync(context.Guild.Id);
            if (guild is null)
            {
                _logger.DatabaseGuildNotFound(context.Guild.Id);
                await context.EditResponseAsync(GeneralStrings.GuildNotFound);
                return;
            }

            if (guild.LegalsAccepted)
            {
                await context.EditResponseAsync(GeneralStrings.LegalsAlreadyAccepted);
                return;
            }

            DiscordButtonComponent button = new(DiscordButtonStyle.Success, $"accept_legals_{context.Guild.Id}_{DateTimeOffset.Now:yyyy-MM-dd_HH-mm-ss-fffffff}", "Accept Legals.");
            DiscordMessageBuilder messageBuilder = new();
            messageBuilder.AddActionRowComponent(button);
            string content = GeneralStrings.LegalsInformation
                .Replace("%PP%", UriStrings.GitHubRepoPrivacyPolicyUrl, StringComparison.OrdinalIgnoreCase)
                .Replace("%TOS%", UriStrings.GitHubRepoTosUrl, StringComparison.OrdinalIgnoreCase)
                .Replace("%LICENSE%", UriStrings.GitHubRepoLicenseUrl, StringComparison.OrdinalIgnoreCase);

            messageBuilder.WithContent(content);

            DiscordMessage message = await context.EditResponseAsync(messageBuilder);
            InteractivityResult<ComponentInteractionCreatedEventArgs> result = await message.WaitForButtonAsync(context.User, TimeSpan.FromMinutes(30));
            if (result.TimedOut)
            {
                await context.EditResponseAsync("You haven't accepted the legal terms within the given time. Please accept them to continue using the bot.");
                return;
            }

            // Discord shows the click as failed without an answer of its own
            await result.Result.Interaction.CreateResponseAsync(DiscordInteractionResponseType.DeferredMessageUpdate);

            await _dbActions.UpdateGuildAsync(context.Guild.Id, legalsAccepted: true);

            await context.EditResponseAsync(GeneralStrings.LegalsAccepted);
        }
    }
}
