using System;
using System.Collections.Generic;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;

namespace AzzyBot.Bot.Tests.Services.General;

/// <summary>
/// Answers every request with the next response of a fixed sequence and counts the requests.
/// </summary>
public sealed class FakeHttpMessageHandler(IEnumerable<FakeResponse> responses) : HttpMessageHandler
{
    private readonly Queue<FakeResponse> _responses = new(responses);

    public HttpRequestMessage? LastRequest { get; private set; }
    public int RequestCount { get; private set; }

    /// <summary>
    /// Gets the address of each request in the order of the calls.
    /// </summary>
    public IList<string> Addresses { get; } = [];

    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(request);
        cancellationToken.ThrowIfCancellationRequested();

        LastRequest = request;
        RequestCount++;
        Addresses.Add($"{request.RequestUri?.AbsoluteUri}");
        if (!_responses.TryDequeue(out FakeResponse? next))
            throw new InvalidOperationException("No response is left.");

        if (next.Failure is not null)
            return Task.FromException<HttpResponseMessage>(next.Failure);

        HttpResponseMessage response = new(next.StatusCode)
        {
            Content = new StringContent(next.Content)
        };
        response.Headers.RetryAfter = next.RetryAfter;

        return Task.FromResult(response);
    }
}
