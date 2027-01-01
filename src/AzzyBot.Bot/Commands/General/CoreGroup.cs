using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics.CodeAnalysis;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Bot.Autocompletes.General;
using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Enums.General;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Settings;
using AzzyBot.Core.Constants;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Commands.General;

[Command("core")]
[RequireGuild]
[ModuleActivatedCheck([AzzyModules.LegalTerms])]
internal sealed class CoreGroup(ILogger<CoreGroup> logger, IOptions<AzzyBotSettings> settings, ICronJobManager cronJobManager, IDbActions dbActions)
{
    private readonly ILogger<CoreGroup> _logger = logger;
    private readonly AzzyBotSettings _settings = settings.Value;
    private readonly ICronJobManager _cronJobManager = cronJobManager;
    private readonly IDbActions _dbActions = dbActions;

    [Command("force-channel-permissions-check")]
    [Description("Forces a check of the permissions of the bot in the channels that it uses on this server.")]
    [RequirePermissions(botPermissions: [], userPermissions: [DiscordPermission.Administrator])]
    [DiscordAdministratorCheck]
    public ValueTask ForceChannelPermissionsCheckAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return ForceChannelPermissionsCheckCoreAsync(context, context.Guild);
    }

    private async ValueTask ForceChannelPermissionsCheckCoreAsync(SlashCommandContext context, DiscordGuild discordGuild)
    {
        _logger.CommandRequested(nameof(ForceChannelPermissionsCheckAsync), context.User.Username);

        GuildEntity? guild = await _dbActions.ReadGuildAsync(discordGuild.Id, GuildIncludes.Everything);
        if (guild is null)
        {
            await context.RespondAsync(GeneralTextConstants.GuildNotFound);
            return;
        }

        _cronJobManager.RunAzzyBotCheckPermissionsJob(guild);
        await context.EditResponseAsync("I initiated a check of my permissions on this server. Its owner gets a message if one is missing.");
    }

    [Command("help")]
    [Description("Gives you an overview about all the available commands.")]
    public ValueTask HelpAsync
    (
        SlashCommandContext context,
        [Description("The command you want to get more information about.")][SlashAutoCompleteProvider<AzzyHelpAutocomplete>] string? command = null
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Client.CurrentApplication.Owners, nameof(context));
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));
        ArgumentNullException.ThrowIfNull(context.Member, nameof(context));

        return HelpCoreAsync(context, context.Client.CurrentApplication.Owners, context.Guild, context.Member, command);
    }

    private async ValueTask HelpCoreAsync(SlashCommandContext context, IEnumerable<DiscordUser> botOwners, DiscordGuild guild, DiscordMember member, string? command)
    {
        _logger.CommandRequested(nameof(HelpAsync), context.User.Username);

        ulong guildId = guild.Id;

        bool adminServer = botOwners.Any(u => u.Id == context.User.Id && member.Permissions.HasPermission(DiscordPermission.Administrator) && guildId == _settings.ServerId);
        bool approvedDebug = guildId == _settings.ServerId;
        List<DiscordEmbed> embeds = [with(10)];
        if (string.IsNullOrWhiteSpace(command))
        {
            AzzyHelpViewer viewer = new()
            {
                IsAdminServer = adminServer,
                IsApprovedDebug = approvedDebug,
                Member = member
            };
            foreach (KeyValuePair<string, List<CommandHelp>> pair in AzzyHelp.GetAllCommands(context.Extension.Commands, viewer))
            {
                if (embeds.Count is 10)
                    break;

                DiscordEmbed embed = HelpEmbeds.BuildAzzyHelpEmbed(pair.Value);
                embeds.Add(embed);
            }
        }
        else
        {
            AzzyHelpViewer viewer = new()
            {
                IsAdminServer = adminServer,
                IsApprovedDebug = approvedDebug,
                Member = member
            };
            if (AzzyHelp.IsHidden(context.Extension.Commands, command, viewer))
            {
                await context.EditResponseAsync(GeneralTextConstants.CommandForAdministrators);
                return;
            }

            CommandHelp? helpCommand = AzzyHelp.FindCommand(context.Extension.Commands, command, viewer);
            if (helpCommand is null)
            {
                await context.EditResponseAsync(GeneralTextConstants.CommandNotFound);
                return;
            }

            DiscordEmbed embed = HelpEmbeds.BuildAzzyHelpEmbed(helpCommand);
            embeds.Add(embed);
        }

        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guild.Id);
        if (embeds.Count is not 10 && azuraCast is null)
        {
            DiscordEmbed embed = HelpEmbeds.BuildAzzyHelpSetupEmbed();
            embeds.Add(embed);
        }

        DiscordMessageBuilder messageBuilder = new();
        messageBuilder.AddEmbeds(embeds);

        await context.EditResponseAsync(messageBuilder);
    }

    [Command("stats")]
    [SuppressMessage("Design", "MA0182:Avoid unused internal types", Justification = "DSharpPlus finds it as a nested type of the group (2026-12-28).")]
    internal sealed class CoreStats(IOptions<AppStats> stats, IOptions<AzzyBotSettings> settings, ILogger<CoreStats> logger, TimeProvider timeProvider)
    {
        private readonly AppStats _stats = stats.Value;
        private readonly AzzyBotSettings _settings = settings.Value;
        private readonly ILogger<CoreStats> _logger = logger;
        private readonly TimeProvider _timeProvider = timeProvider;

        [Command("hardware")]
        [Description("Shows information about the hardware side of the bot.")]
        public ValueTask HardwareStatsAsync(SlashCommandContext context)
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

            return HardwareStatsCoreAsync(context, context.Guild);
        }

        private async ValueTask HardwareStatsCoreAsync(SlashCommandContext context, DiscordGuild guild)
        {
            _logger.CommandRequested(nameof(HardwareStatsAsync), context.User.Username);

            Uri avatarUrl = new(context.Client.CurrentUser.AvatarUrl);
            DiscordEmbed embed = await BotStatsEmbeds.BuildAzzyHardwareStatsEmbedAsync(avatarUrl, context.Client.GetConnectionLatency(guild.Id).Milliseconds, _settings.IsRunningInContainer, _timeProvider.GetLocalNow());

            await context.EditResponseAsync(embed);
        }

        [Command("info")]
        [Description("Shows information about the bot and its components.")]
        public ValueTask InfoStatsAsync(SlashCommandContext context)
        {
            ArgumentNullException.ThrowIfNull(context);

            return InfoStatsCoreAsync(context);
        }

        private async ValueTask InfoStatsCoreAsync(SlashCommandContext context)
        {
            _logger.CommandRequested(nameof(InfoStatsAsync), context.User.Username);

            Uri avatarUrl = new(context.Client.CurrentUser.AvatarUrl);
            string dsharpPlusVersion = context.Client.VersionString.Split('+')[0];
            DiscordEmbed embed = BotStatsEmbeds.BuildAzzyInfoStatsEmbed(avatarUrl, dsharpPlusVersion, _stats.Commit, _stats.CompilationDate, _stats.LocCs);

            await context.EditResponseAsync(embed);
        }

        [Command("ping")]
        [Description("Ping the bot and get the latency to discord.")]
        public ValueTask PingAsync(SlashCommandContext context)
        {
            ArgumentNullException.ThrowIfNull(context);
            ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

            return PingCoreAsync(context, context.Guild);
        }

        private async ValueTask PingCoreAsync(SlashCommandContext context, DiscordGuild guild)
        {
            _logger.CommandRequested(nameof(PingAsync), context.User.Username);

            await context.RespondAsync(string.Create(CultureConstants.UserText, $"Pong! {context.Client.GetConnectionLatency(guild.Id).Milliseconds} ms"));
        }
    }
}
