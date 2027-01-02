#nullable enable

using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Net.Mime;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace SharedCode.Testing;

/// <summary>
/// A primary handler that records every request it receives, with its body, and answers through a function of the test.
/// </summary>
internal sealed class FakeHttpHandler : HttpMessageHandler
{
    private readonly Func<HttpSeenRequest, CancellationToken, Task<HttpResponseMessage>> _respond;
    private readonly List<HttpSeenRequest> _seen = [];
    private readonly Lock _gate = new();

    public FakeHttpHandler(Func<HttpSeenRequest, CancellationToken, Task<HttpResponseMessage>> respond)
    {
        ArgumentNullException.ThrowIfNull(respond);

        _respond = respond;
    }

    [SuppressMessage("Code Smell", "S2365:Properties should not make collection or array copies", Justification = "Each read gives the requests up to then, which a test asserts on (2027-01-02).")]
    public IReadOnlyList<HttpSeenRequest> Seen
    {
        get
        {
            lock (_gate)
            {
                return [.. _seen];
            }
        }
    }

    public static FakeHttpHandler Answering(Func<HttpSeenRequest, HttpResponseMessage> respond)
        => new((request, _) => Task.FromResult(respond(request)));

    public static FakeHttpHandler Answering(HttpStatusCode status, string contentType, string body)
        => Answering(_ => Respond(status, contentType, body));

    public static FakeHttpHandler NeverAnswering()
        => new(static async (_, cancellationToken) => await StallAsync(cancellationToken));

    /// <summary>
    /// Gives no answer and waits until the call is cancelled.
    /// </summary>
    /// <param name="cancellationToken">The token of the call.</param>
    /// <exception cref="InvalidOperationException">Never, because only the cancel ends the wait.</exception>
    public static async Task<HttpResponseMessage> StallAsync(CancellationToken cancellationToken)
    {
        await Task.Delay(Timeout.InfiniteTimeSpan, TimeProvider.System, cancellationToken);
        throw new InvalidOperationException("The cancelled wait cannot end.");
    }

    public static HttpResponseMessage Respond(HttpStatusCode status, string contentType, string body)
    {
        HttpResponseMessage response = new(status) { Content = new StringContent(body, Encoding.UTF8) };
        response.Content.Headers.ContentType = MediaTypeHeaderValue.Parse(contentType);
        return response;
    }

    public static HttpResponseMessage Json(string body)
        => Respond(HttpStatusCode.OK, MediaTypeNames.Application.Json, body);

    /// <summary>
    /// Gives the answer of an unavailable server.
    /// </summary>
    public static HttpResponseMessage CreateUnavailable()
        => Respond(HttpStatusCode.ServiceUnavailable, MediaTypeNames.Text.Plain, "down");

    /// <summary>
    /// Gives an answer of an unavailable server that asks for a wait before the next request.
    /// </summary>
    /// <param name="retryAfter">The wait that the answer asks for.</param>
    public static HttpResponseMessage CreateRetryLater(in TimeSpan retryAfter)
    {
        HttpResponseMessage response = CreateUnavailable();
        response.Headers.RetryAfter = new RetryConditionHeaderValue(retryAfter);
        return response;
    }

    /// <summary>
    /// Gives an answer that redirects to a location with status 302.
    /// </summary>
    /// <param name="location">The target of the redirect.</param>
    /// <param name="content">The body of the answer, or <see langword="null"/> for an empty one.</param>
    public static HttpResponseMessage Redirect(Uri location, HttpContent? content = null)
    {
        HttpResponseMessage response = new(HttpStatusCode.Found) { Content = content ?? new ByteArrayContent([]) };
        response.Headers.Location = location;
        return response;
    }

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        Dictionary<string, string> headers = [with(StringComparer.OrdinalIgnoreCase)];
        foreach (KeyValuePair<string, IEnumerable<string>> header in request.Headers)
        {
            headers[header.Key] = string.Join(',', header.Value);
        }

        byte[] body = [];
        if (request.Content is not null)
        {
            // The headers hold the length only after something has asked for it, as the transport does.
            _ = request.Content.Headers.ContentLength;
            foreach (KeyValuePair<string, IEnumerable<string>> header in request.Content.Headers)
            {
                headers[header.Key] = string.Join(',', header.Value);
            }

            body = await request.Content.ReadAsByteArrayAsync(cancellationToken);
        }

        HttpSeenRequest seen = new(request.Method, request.RequestUri ?? throw new InvalidOperationException("The request has no URI."), headers, body, request.Version, request.VersionPolicy);
        lock (_gate)
        {
            _seen.Add(seen);
        }

        HttpResponseMessage response = await _respond(seen, cancellationToken);
        response.RequestMessage = request;
        return response;
    }
}
