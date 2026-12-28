using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Core.Constants;
using AzzyBot.Core.Utilities.General;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Hosting;

namespace AzzyBot.Bot.Autocompletes.General;

internal sealed class AzzyViewLogsAutocomplete(IHostEnvironment environment) : IAutoCompleteProvider
{
    private readonly string _logsDirectory = Path.GetFullPath("Logs", environment.ContentRootPath);

    public ValueTask<IEnumerable<DiscordAutoCompleteChoice>> AutoCompleteAsync(AutoCompleteContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        string? search = context.UserInput;
        List<DiscordAutoCompleteChoice> results = [with(25)];
        foreach (string file in FileSharedUtils.GetFilesInDirectory(_logsDirectory).OrderDescending(StringComparer.Ordinal))
        {
            if (results.Count is 25)
                break;

            FileInfo fileInfo = new(file);
            if (!string.IsNullOrWhiteSpace(search) && !fileInfo.Name.Contains(search, StringComparison.OrdinalIgnoreCase))
                continue;

            results.Add(new(string.Create(CultureConstants.UserText, $"{fileInfo.Name} ({double.Round(fileInfo.Length / (1024.0 * 1024.0), 2, MidpointRounding.ToEven)} MB)"), fileInfo.Name));
        }

        return ValueTask.FromResult<IEnumerable<DiscordAutoCompleteChoice>>(results);
    }
}
