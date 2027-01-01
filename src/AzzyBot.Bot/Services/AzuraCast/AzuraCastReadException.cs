using System;
using System.Globalization;
using System.Net;
using System.Net.Http;

namespace AzzyBot.Bot.Services.AzuraCast;

/// <summary>
/// AzuraCast answered a request with an error that says nothing about the permissions of the API key.
/// </summary>
internal sealed class AzuraCastReadException : Exception
{
    public AzuraCastReadException()
    { }

    public AzuraCastReadException(string? message)
        : base(message)
    { }

    public AzuraCastReadException(string? message, Exception? innerException)
        : base(message, innerException)
    { }

    public string Endpoint { get; init; } = string.Empty;
    public HttpStatusCode StatusCode { get; init; }

    public static AzuraCastReadException ForStatus(string endpoint, HttpStatusCode statusCode, Exception innerException)
        => new(string.Create(CultureInfo.InvariantCulture, $"AzuraCast answered the request to {endpoint} with the status {(int)statusCode}."), innerException)
        {
            Endpoint = endpoint,
            StatusCode = statusCode
        };

    /// <summary>
    /// Says to a user what happened and what to do now.
    /// </summary>
    public string DescribeForUser()
    {
        string address = $"/api/{Endpoint.Split('?')[0]}";
        if (StatusCode is HttpStatusCode.NotFound)
            return $"AzuraCast did not find `{address}`. Please check that it still exists there.";

        if (StatusCode is HttpStatusCode.TooManyRequests)
            return $"AzuraCast received too many requests and did not answer `{address}`. Please try again later.";

        return string.Create(CultureInfo.InvariantCulture, $"AzuraCast refused the request to `{address}` with the status {(int)StatusCode}.");
    }

    public override string ToString()
        => string.Create(CultureInfo.InvariantCulture, $"{base.ToString()}{Environment.NewLine}{nameof(Endpoint)}: {Endpoint}{Environment.NewLine}{nameof(StatusCode)}: {(int)StatusCode}");
}
