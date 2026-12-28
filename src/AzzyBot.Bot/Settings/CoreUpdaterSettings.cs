using System.ComponentModel.DataAnnotations;

namespace AzzyBot.Bot.Settings;

internal sealed record class CoreUpdaterSettings
{
    /// <summary>
    /// Whether to display the changelog when the bot finds an update.
    /// </summary>
    [Required]
    public required bool DisplayChangelog { get; set; }

    /// <summary>
    /// Whether to display instructions on how to update when the bot finds an update.
    /// </summary>
    [Required]
    public required bool DisplayInstructions { get; set; }
}
