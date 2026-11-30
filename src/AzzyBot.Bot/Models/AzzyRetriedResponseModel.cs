using System;
using System.Net.Http;

namespace AzzyBot.Bot.Models;

/// <summary>
/// Represents the final response of a request that was retried because of rate limits.
/// </summary>
public sealed class AzzyRetriedResponseModel(HttpRequestMessage request, HttpResponseMessage response, int retries) : IDisposable
{
    /// <summary>
    /// The last request that was sent.
    /// </summary>
    public HttpRequestMessage Request { get; } = request;

    /// <summary>
    /// The response to the last request.
    /// </summary>
    public HttpResponseMessage Response { get; } = response;

    /// <summary>
    /// The number of retries before the response was received.
    /// </summary>
    public int Retries { get; } = retries;

    public void Dispose()
    {
        Response.Dispose();
        Request.Dispose();
    }
}
