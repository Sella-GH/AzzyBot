using System.Net.Http;

namespace AzzyBot.Bot.Tests.Services.General;

/// <summary>
/// Hands out clients over one handler, which they leave undisposed, so that every call gets a working client.
/// </summary>
public sealed class FakeHttpClientFactory(HttpMessageHandler handler) : IHttpClientFactory
{
    public HttpClient CreateClient(string name)
        => new(handler, disposeHandler: false);
}
