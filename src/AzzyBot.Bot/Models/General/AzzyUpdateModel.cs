using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.General;

/// <summary>
/// Represents an update from the AzzyBot GitHub repository.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzzyUpdateModel
{
    /// <summary>
    /// The name of the update.
    /// </summary>
    public required string Name { get; init; }

    /// <summary>
    /// When the update was created.
    /// </summary>
    public required string CreatedAt { get; init; }

    /// <summary>
    /// The body of the update.
    /// </summary>
    public required string Body { get; init; }
}
