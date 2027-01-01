using System;
using System.Diagnostics.CodeAnalysis;
using System.Net;
using System.Net.Http;

namespace AzzyBot.Bot.Services.AzuraCast;

/// <summary>
/// AzuraCast, or a proxy in front of it, answered a read or an upload with an error that says nothing about the permissions of the API key.
/// </summary>
[SuppressMessage("Roslynator", "RCS1194:Implement exception constructors", Justification = "AzuraCast answered, so there is no error of the connection to name (2027-01-01).")]
internal sealed class AzuraCastRequestException : HttpRequestException
{
    public AzuraCastRequestException()
    { }

    public AzuraCastRequestException(string? message)
        : base(message)
    { }

    public AzuraCastRequestException(string? message, Exception? innerException)
        : base(message, innerException)
    { }

    public AzuraCastRequestException(string? message, Exception? innerException, HttpStatusCode? statusCode)
        : base(message, innerException, statusCode)
    { }

    public string Endpoint { get; init; } = string.Empty;

    public static AzuraCastRequestException ForStatus(string endpoint, HttpStatusCode statusCode, Exception innerException)
        => new($"AzuraCast answered the request to {endpoint} with the status {statusCode:D}.", innerException, statusCode) { Endpoint = endpoint };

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

        if (StatusCode is HttpStatusCode.RequestEntityTooLarge)
            return "The file is too large for the server. AzuraCast or a proxy in front of it limits the size. Please try a smaller file.";

        return $"AzuraCast refused the request to `{address}` with the status {StatusCode:D}.";
    }

    public override string ToString()
        => $"{base.ToString()}{Environment.NewLine}{nameof(Endpoint)}: {Endpoint}{Environment.NewLine}{nameof(StatusCode)}: {StatusCode:D}";
}
