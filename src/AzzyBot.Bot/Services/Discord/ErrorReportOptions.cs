using System;
using System.Collections.Generic;
using System.Linq;

using AzzyBot.Bot.Commands.General;

using DSharpPlus.Commands.Trees;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// The options of a failed command, as the error report names them.
/// </summary>
internal static class ErrorReportOptions
{
    /// <summary>
    /// Says whether the command got an option that holds a secret.
    /// </summary>
    public static bool HasSecret(IReadOnlyDictionary<CommandParameter, object?> arguments)
    {
        ArgumentNullException.ThrowIfNull(arguments);

        return arguments.Any(static a => a.Value is not null && a.Key.Attributes.OfType<SecretOptionAttribute>().Any());
    }

    public static IReadOnlyDictionary<string, string> Describe(IReadOnlyDictionary<CommandParameter, object?> arguments)
    {
        ArgumentNullException.ThrowIfNull(arguments);

        Dictionary<string, string> options = new(arguments.Count, StringComparer.Ordinal);
        foreach (KeyValuePair<CommandParameter, object?> pair in arguments)
        {
            string name = pair.Key.Name;
            string value = $"{pair.Value}";
            if (string.IsNullOrEmpty(value))
            {
                value = "undefined";
            }
            else if (pair.Key.Attributes.OfType<SecretOptionAttribute>().Any())
            {
                value = "set";
            }

            if (!string.IsNullOrEmpty(name) && value is not "0")
                options.Add(name, value);
        }

        return options;
    }
}
