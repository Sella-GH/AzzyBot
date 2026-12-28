using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents an error from an AzuraCast update.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraUpdateError
{
    /// <summary>
    /// The error message.
    /// </summary>
    public required string FormattedMessage { get; init; }
}
