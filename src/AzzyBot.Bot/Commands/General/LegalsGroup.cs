using System;
using System.ComponentModel;
using System.Globalization;
using System.Threading.Tasks;

using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Resources;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Models.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;
using DSharpPlus.EventArgs;
using DSharpPlus.Interactivity;
using DSharpPlus.Interactivity.Extensions;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Commands.General;

[Command("legals")]
[RequireGuild]
[RequirePermissions(botPermissions: [], userPermissions: [DiscordPermission.Administrator])]
internal sealed class LegalsGroup(ILogger<LegalsGroup> logger, IDbActions dbActions, TimeProvider timeProvider)
{
    private readonly ILogger<LegalsGroup> _logger = logger;
    private readonly IDbActions _dbActions = dbActions;
    private readonly TimeProvider _timeProvider = timeProvider;

    [Command("accept-legals")]
    [DiscordAdministratorCheck]
    [Description("Provides you the links and guides you through the steps how to accept the legal conditions.")]
    public ValueTask AcceptLegalsAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return AcceptLegalsCoreAsync(context, context.Guild);
    }

    private async ValueTask AcceptLegalsCoreAsync(SlashCommandContext context, DiscordGuild discordGuild)
    {
        _logger.CommandRequested(nameof(AcceptLegalsAsync), context.User.Username);

        GuildEntity? guild = await _dbActions.ReadGuildAsync(discordGuild.Id);
        if (guild is null)
        {
            _logger.DatabaseGuildNotFound(discordGuild.Id);
            await context.EditResponseAsync(GeneralTextConstants.GuildNotFound);
            return;
        }

        if (guild.LegalsAccepted)
        {
            await context.EditResponseAsync(GeneralTextConstants.LegalsAlreadyAccepted);
            return;
        }

        DiscordButtonComponent button = new(DiscordButtonStyle.Success, string.Create(CultureInfo.InvariantCulture, $"accept_legals_{discordGuild.Id}_{_timeProvider.GetLocalNow():yyyy-MM-dd_HH-mm-ss-fffffff}"), "Accept Legals.");
        DiscordMessageBuilder messageBuilder = new();
        messageBuilder.AddActionRowComponent(button);
        string content = GeneralTextConstants.LegalsInformation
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

        // Discord shows the click as failed without an answer of its own.
        await result.Result.Interaction.CreateResponseAsync(DiscordInteractionResponseType.DeferredMessageUpdate);

        GuildUpdate guildUpdate = new() { LegalsAccepted = true };
        await _dbActions.UpdateGuildAsync(discordGuild.Id, guildUpdate);

        await context.EditResponseAsync(GeneralTextConstants.LegalsAccepted);
    }
}
