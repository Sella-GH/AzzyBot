using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.General;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Settings;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Autocompletes.General;

internal sealed class AzzyHelpAutocomplete(IOptions<AzzyBotSettings> settings) : IAutoCompleteProvider
{
    private readonly AzzyBotSettings _settings = settings.Value;

    public ValueTask<IEnumerable<DiscordAutoCompleteChoice>> AutoCompleteAsync(AutoCompleteContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Client.CurrentApplication.Owners, nameof(context));
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));
        ArgumentNullException.ThrowIfNull(context.Member, nameof(context));

        IEnumerable<DiscordUser> botOwners = context.Client.CurrentApplication.Owners;
        ulong guildId = context.Guild.Id;
        DiscordMember member = context.Member;

        bool adminServer = botOwners.Any(u => u.Id == context.User.Id && member.Permissions.HasPermission(DiscordPermission.Administrator) && guildId == _settings.ServerId);
        bool approvedDebug = guildId == _settings.ServerId;
        string? search = context.UserInput;
        List<DiscordAutoCompleteChoice> results = [with(25)];
        AzzyHelpViewer viewer = new()
        {
            IsAdminServer = adminServer,
            IsApprovedDebug = approvedDebug,
            Member = member
        };
        foreach (List<CommandHelp> commandHelps in AzzyHelp.GetAllCommands(context.Extension.Commands, viewer).Select(static k => k.Value))
        {
            if (results.Count is 25)
                break;

            foreach (string commandName in commandHelps.Where(r => string.IsNullOrWhiteSpace(search) || r.Name.Contains(search, StringComparison.OrdinalIgnoreCase)).Select(static r => r.Name))
            {
                if (results.Count is 25)
                    break;

                results.Add(new(commandName, commandName));
            }
        }

        return ValueTask.FromResult<IEnumerable<DiscordAutoCompleteChoice>>(results);
    }
}
