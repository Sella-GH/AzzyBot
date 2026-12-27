using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the data for a media file upload to AzuraCast.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraFileUploadModel
{
    /// <summary>
    /// The relative path of the media file.
    /// </summary>
    public string Path { get; init; }

    /// <summary>
    /// The media file's name.
    /// </summary>
    public string File { get; init; }

    public AzuraFileUploadModel(string path, string file)
    {
        Path = path;
        File = file;
    }
}
