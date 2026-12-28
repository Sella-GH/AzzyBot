using System.Net;
using System.Net.Http.Headers;

namespace AzzyBot.Bot.Tests.Services.General;

/// <summary>
/// What a <see cref="FakeHttpMessageHandler"/> answers one request with.
/// </summary>
public sealed record class FakeResponse(HttpStatusCode StatusCode, RetryConditionHeaderValue? RetryAfter = null)
{
    public string Content { get; init; } = "content";
}
