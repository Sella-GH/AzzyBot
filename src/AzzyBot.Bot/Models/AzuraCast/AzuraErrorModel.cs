using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraErrorModel
{
    /// <summary>
    /// The numeric code of the error.
    /// </summary>
    public int Code { get; init; }

    /// <summary>
    /// The programmatic class of error.
    /// </summary>
    public string Type { get; init; }

    /// <summary>
    /// The text description of the error.
    /// </summary>
    public string Message { get; init; }

    /// <summary>
    /// The HTML-formatted text description of the error.
    /// </summary>
    public string FormattedMessage { get; init; }

    public AzuraErrorModel(int code, string type, string message, string formattedMessage)
    {
        Code = code;
        Type = type;
        Message = message;
        FormattedMessage = formattedMessage;
    }
}
