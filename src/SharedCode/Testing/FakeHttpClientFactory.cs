#nullable enable

using System.Net.Http;

namespace SharedCode.Testing;

/// <summary>
/// Hands out a client on the given handler under every name.
/// </summary>
internal sealed class FakeHttpClientFactory(HttpMessageHandler handler) : IHttpClientFactory
{
    public HttpClient CreateClient(string name)
        => new(handler, disposeHandler: false);
}
