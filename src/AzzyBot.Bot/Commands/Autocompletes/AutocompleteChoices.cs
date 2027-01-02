using System;
using System.Globalization;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Commands.Autocompletes;

/// <summary>
/// Creates the suggestions whose names come from outside the bot, so that one unusual name does not take away all the others.
/// </summary>
public static class AutocompleteChoices
{
    /// <summary>
    /// The longest name that Discord accepts for a suggestion.
    /// </summary>
    private const int MaxNameLength = 100;
    private const string Ellipsis = "\u2026";

    /// <summary>
    /// Creates a suggestion with a shortened name when the name is too long, and with the value as its name when there is none.
    /// </summary>
    /// <param name="name">What the member reads.</param>
    /// <param name="value">What the command gets, a number for an option that takes one and otherwise a text.</param>
    public static DiscordAutoCompleteChoice Create(string name, object value)
    {
        ArgumentNullException.ThrowIfNull(value);

        string visibleName = (string.IsNullOrWhiteSpace(name))
            ? Convert.ToString(value, CultureInfo.InvariantCulture) ?? string.Empty
            : name;

        return new(Shorten(visibleName), value);
    }

    private static string Shorten(string name)
    {
        if (name.Length <= MaxNameLength)
            return name;

        int length = MaxNameLength - Ellipsis.Length;
        // A character outside the basic plane takes two places, and half of one is no valid text
        if (char.IsHighSurrogate(name[length - 1]))
            length--;

        return $"{name.AsSpan(0, length)}{Ellipsis}";
    }
}
