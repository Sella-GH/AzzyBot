using System.Text.Json.Serialization;

using Dameng.SepEx;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the basic data for a song from AzuraCast.
/// </summary>
[GenSepParsable]
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public partial record class AzuraSongBasicDataModel
{
    /// <summary>
    /// The song artist.
    /// </summary>
    public required string Artist { get; set; }

    /// <summary>
    /// The song title.
    /// </summary>
    public required string Title { get; set; }

    /// <summary>
    /// The song album.
    /// </summary>
    public string Album { get; set; } = string.Empty;

    /// <summary>
    /// The song duration in seconds.
    /// </summary>
    public int Length { get; set; }
}
