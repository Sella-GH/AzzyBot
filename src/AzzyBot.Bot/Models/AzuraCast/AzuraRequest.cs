using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the data for a song request.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraRequest
{
    /// <summary>
    /// Requestable ID unique identifier
    /// </summary>
    public required string RequestId { get; set; }

    /// <summary>
    /// The song that is attached to the identifier.
    /// </summary>
    public required AzuraSongData Song { get; set; }
}
