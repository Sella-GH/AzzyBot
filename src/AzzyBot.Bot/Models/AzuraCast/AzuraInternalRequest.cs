using System.Collections.Generic;
using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the data for an internal song request.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraInternalRequest
{
    /// <summary>
    /// The current directory of the request.
    /// </summary>
    public string CurrentDirectory { get; init; }

    /// <summary>
    /// The directories that are part of the request.
    /// </summary>
    [JsonPropertyName("dirs")]
    public IReadOnlyList<string> Directories { get; init; } = [];

    /// <summary>
    /// What the request is doing.
    /// </summary>
    public string Do { get; init; }

    /// <summary>
    /// The files paths that are part of the request.
    /// </summary>
    public IReadOnlyList<string> Files { get; init; }

    public AzuraInternalRequest(string currentDirectory, string doing, IReadOnlyList<string> files)
    {
        CurrentDirectory = currentDirectory;
        Do = doing;
        Files = files;
    }
}
