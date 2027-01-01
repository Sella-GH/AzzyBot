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

    /// <summary>
    /// Gets whether a read throws after a status from 400 to 499 that does not refuse the key, instead of giving <see langword="null"/>.
    /// An upload always throws then.
    /// </summary>
    public bool ThrowsOnClientError { get; init; }
}
