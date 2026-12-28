namespace AzzyBot.Bot.Models.General;

/// <summary>
/// How a web request is sent and reported.
/// </summary>
internal sealed record class WebRequestOptions
{
    public bool AcceptJson { get; init; }
    public bool AcceptImage { get; init; }
    public bool UseCache { get; init; }
    public bool LogFailure { get; init; } = true;
}
