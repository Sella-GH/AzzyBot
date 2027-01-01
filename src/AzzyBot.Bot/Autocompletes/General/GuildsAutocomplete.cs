using System;
using System.Collections.Generic;
using System.Globalization;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Settings;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Autocompletes.General;

internal sealed class GuildsAutocomplete(IOptions<AzzyBotSettings> settings, IDiscordBotService botService) : IAutoCompleteProvider
{
    private readonly AzzyBotSettings _settings = settings.Value;
    private readonly IDiscordBotService _botService = botService;

    public ValueTask<IEnumerable<DiscordAutoCompleteChoice>> AutoCompleteAsync(AutoCompleteContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        IReadOnlyDictionary<ulong, DiscordGuild> guilds = _botService.GetDiscordGuilds;
        if (guilds.Count is 0)
            return ValueTask.FromResult<IEnumerable<DiscordAutoCompleteChoice>>([]);

        string commandName = context.Command.Name;
        string? search = context.UserInput;
        List<DiscordAutoCompleteChoice> results = [with(25)];
        foreach (DiscordGuild guild in guilds.Values)
        {
            if (results.Count is 25)
                break;

            if (!string.IsNullOrWhiteSpace(search) && !guild.Name.Contains(search, StringComparison.OrdinalIgnoreCase))
                continue;

            if (guild.Id == _settings.ServerId && commandName is not "get-joined-server")
                continue;

            results.Add(AutocompleteChoices.Create($"{guild.Name} ({guild.Id})", guild.Id.ToString(CultureInfo.InvariantCulture)));
        }

        return ValueTask.FromResult<IEnumerable<DiscordAutoCompleteChoice>>(results);
    }
}
