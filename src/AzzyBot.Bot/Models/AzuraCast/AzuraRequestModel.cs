using System;
using System.Collections.Generic;
using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the data for an internal song request.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraInternalRequestModel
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

    public AzuraInternalRequestModel(string currDir, string doing, IReadOnlyList<string> files)
    {
        CurrentDirectory = currDir;
        Do = doing;
        Files = files;
    }
}

/// <summary>
/// Represents the data for a song request.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraRequestModel
{
    /// <summary>
    /// Requestable ID unique identifier
    /// </summary>
    public required string RequestId { get; set; }

    /// <summary>
    /// The song that is attached to the identifier.
    /// </summary>
    public required AzuraSongDataModel Song { get; set; }
}

/// <summary>
/// Represents a song request inside the queue.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraRequestQueueItemModel
{
    /// <summary>
    /// The timestamp of when the song was requested.
    /// </summary>
    public required DateTimeOffset Timestamp { get; init; }

    /// <summary>
    /// The id of the request in the queue.
    /// </summary>
    public required int Id { get; init; }

    /// <summary>
    /// A portion of data connected to the song requested.
    /// </summary>
    public required AzuraTrackModel Track { get; init; }
}
