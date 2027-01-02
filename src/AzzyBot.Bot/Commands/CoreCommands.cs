using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics.CodeAnalysis;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Bot.Commands.Autocompletes;
using AzzyBot.Bot.Commands.Checks;
using AzzyBot.Bot.Enums;
using AzzyBot.Bot.Helpers;
using AzzyBot.Bot.Logging;
using AzzyBot.Bot.Models;
using AzzyBot.Bot.Services.Interfaces;
using AzzyBot.Bot.Settings;
using AzzyBot.Bot.Utilities;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.Interfaces;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Commands;

[SuppressMessage("Design", "CA1034:Nested types should not be visible", Justification = "DSharpPlus best practice")]
public sealed class CoreCommands
{
    [Command("core"), RequireGuild, ModuleActivatedCheck([AzzyModules.LegalTerms])]
    public sealed class CoreGroup(ILogger<CoreGroup> logger, IOptions<AzzyBotSettings> settings, ICronJobManager cronJobManager, IDbActions dbActions)
    {
        private readonly ILogger<CoreGroup> _logger = logger;
        private readonly AzzyBotSettings _settings = settings.Value;
        private readonly ICronJobManager _cronJobManager = cronJobManager;
        private readonly IDbActions _dbActions = dbActions;

        [Command("force-channel-permissions-check"), Description("Forces a check of the permissions for the bot in the necessary channel."), RequirePermissions(botPermissions: [], userPermissions: [DiscordPermission.Administrator]), AdministratorCheck]
        public async ValueTask ForceChannelPermissionsCheckAsync(SlashCommandContext context)
        {
            ArgumentNullException.ThrowIfNull(context);

            _logger.CommandRequested(nameof(ForceChannelPermissionsCheckAsync), context.User.Username);

            GuildEntity? guild = await _dbActions.ReadGuildAsync(_settings.ServerId, loadEverything: true);
            if (guild is null)
            {
                await context.RespondAsync(GeneralStrings.GuildNotFound);
                return;
            }

            _cronJobManager.RunAzzyBotCheckPermissionsJob(guild);
            await context.EditResponseAsync("I initiated a check of the permissions for the bot, please wait a little for the result.");
        }

        [Command("help"), Description("Gives you an overview about all the available commands.")]
        public async ValueTask HelpAsync
        (
            SlashCommandContext context,
            [Description("The command you want to get more information about."), SlashAutoCompleteProvider<AzzyHelpAutocomplete>] string? command = null
        )
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Client.CurrentApplication.Owners);
            ArgumentNullException.ThrowIfNull(context.Guild);
            ArgumentNullException.ThrowIfNull(context.Member);

            _logger.CommandRequested(nameof(HelpAsync), context.User.Username);

            IEnumerable<DiscordUser> botOwners = context.Client.CurrentApplication.Owners;
            ulong guildId = context.Guild.Id;
            DiscordMember member = context.Member;

            bool adminServer = botOwners.Any(u => u.Id == context.User.Id && member.Permissions.HasPermission(DiscordPermission.Administrator) && guildId == _settings.ServerId);
            bool approvedDebug = guildId == _settings.ServerId;
            List<DiscordEmbed> embeds = new(10);
            if (string.IsNullOrWhiteSpace(command))
            {
                foreach (KeyValuePair<string, List<AzzyHelpModel>> kvp in AzzyHelp.GetAllCommands(context.Extension.Commands, adminServer, approvedDebug, member))
                {
                    if (embeds.Count is 10)
                        break;

                    DiscordEmbed embed = EmbedBuilder.BuildAzzyHelpEmbed(kvp.Value);
                    embeds.Add(embed);
                }
            }
            else
            {
                if (AzzyHelp.IsHidden(context.Extension.Commands, command, adminServer, approvedDebug, member))
                {
                    await context.EditResponseAsync(GeneralStrings.CommandForAdministrators);
                    return;
                }

                AzzyHelpModel? helpCommand = AzzyHelp.FindCommand(context.Extension.Commands, command, adminServer, approvedDebug, member);
                if (helpCommand is null)
                {
                    await context.EditResponseAsync(GeneralStrings.CommandNotFound);
                    return;
                }

                DiscordEmbed embed = EmbedBuilder.BuildAzzyHelpEmbed(helpCommand);
                embeds.Add(embed);
            }

            AzuraCastEntity? ac = await _dbActions.ReadAzuraCastAsync(context.Guild.Id);
            if (embeds.Count is not 10 && ac is null)
            {
                DiscordEmbed embed = EmbedBuilder.BuildAzzyHelpSetupEmbed();
                embeds.Add(embed);
            }

            DiscordMessageBuilder messageBuilder = new();
            messageBuilder.AddEmbeds(embeds);

            await context.EditResponseAsync(messageBuilder);
        }

        [Command("stats")]
        public sealed class CoreStats(IOptions<AppStats> stats, ILogger<CoreStats> logger)
        {
            private readonly AppStats _stats = stats.Value;
            private readonly ILogger<CoreStats> _logger = logger;

            [Command("hardware"), Description("Shows information about the hardware side of the bot.")]
            public async ValueTask HardwareStatsAsync(SlashCommandContext context)
            {
                ArgumentNullException.ThrowIfNull(context);
                ArgumentNullException.ThrowIfNull(context.Guild);

                _logger.CommandRequested(nameof(HardwareStatsAsync), context.User.Username);

                Uri avaUrl = new(context.Client.CurrentUser.AvatarUrl);
                DiscordEmbed embed = await EmbedBuilder.BuildAzzyHardwareStatsEmbedAsync(avaUrl, context.Client.GetConnectionLatency(context.Guild.Id).Milliseconds);

                await context.EditResponseAsync(embed);
            }

            [Command("info"), Description("Shows information about the bot and its components.")]
            public async ValueTask InfoStatsAsync(SlashCommandContext context)
            {
                ArgumentNullException.ThrowIfNull(context);

                _logger.CommandRequested(nameof(InfoStatsAsync), context.User.Username);

                Uri avaUrl = new(context.Client.CurrentUser.AvatarUrl);
                string dspVersion = context.Client.VersionString.Split('+')[0];
                DiscordEmbed embed = EmbedBuilder.BuildAzzyInfoStatsEmbed(avaUrl, dspVersion, _stats.Commit, _stats.CompilationDate, _stats.LocCs);

                await context.EditResponseAsync(embed);
            }

            [Command("ping"), Description("Ping the bot and get the latency to discord.")]
            public async ValueTask PingAsync(SlashCommandContext context)
            {
                ArgumentNullException.ThrowIfNull(context);
                ArgumentNullException.ThrowIfNull(context.Guild);

                _logger.CommandRequested(nameof(PingAsync), context.User.Username);

                await context.RespondAsync($"Pong! {context.Client.GetConnectionLatency(context.Guild.Id).Milliseconds} ms");
            }
        }
    }
}
