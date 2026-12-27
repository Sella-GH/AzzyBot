using System;
using System.Net.Http;
using System.Net.Http.Headers;

namespace AzzyBot.Bot.Models.General;

/// <summary>
/// Represents the final response of a request that was retried because of rate limits.
/// </summary>
public sealed class AzzyRetriedResponseModel(HttpResponseMessage response, HttpRequestHeaders requestHeaders, int retries) : IDisposable
{
    /// <summary>
    /// The response to the last request.
    /// </summary>
    public HttpResponseMessage Response { get; } = response;

    /// <summary>
    /// The headers of the last request.
    /// </summary>
    public HttpRequestHeaders RequestHeaders { get; } = requestHeaders;

    /// <summary>
    /// The number of retries before the response was received.
    /// </summary>
    public int Retries { get; } = retries;

    public void Dispose()
        => Response.Dispose();
}
