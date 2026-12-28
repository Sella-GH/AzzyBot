using System;
using System.Globalization;
using System.Linq;

using AzzyBot.Bot.Models.AzuraCast;

namespace AzzyBot.Bot.Services.AzuraCast;

/// <summary>
/// The file that holds the export of a playlist.
/// </summary>
internal static class AzuraCastPlaylistFile
{
    /// <summary>
    /// Builds the name of the file from the id and the short name, of which only letters, digits, hyphens and underscores stay.
    /// </summary>
    public static string BuildName(AzuraPlaylist playlist, string format)
    {
        ArgumentNullException.ThrowIfNull(playlist);
        ArgumentException.ThrowIfNullOrWhiteSpace(format);

        string shortName = string.Concat(playlist.ShortName.Select(KeepSafeCharacter));

        return string.Create(CultureInfo.InvariantCulture, $"{playlist.Id}-{shortName}.{format}");
    }

    private static char KeepSafeCharacter(char character)
        => (char.IsLetterOrDigit(character) || character is '-' or '_') ? character : '_';
}
