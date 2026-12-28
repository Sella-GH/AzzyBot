using System;
using System.Diagnostics.CodeAnalysis;
using System.Net.Http;

using AzzyBot.Bot.Settings;

namespace AzzyBot.Bot.Services.General;

/// <summary>
/// The bot refused to connect to a host, because its address is not public and the settings do not allow it.
/// </summary>
[SuppressMessage("Roslynator", "RCS1194:Implement exception constructors", Justification = "A refused connection has no status code (2026-12-28).")]
internal sealed class PrivateHostException : HttpRequestException
{
    public PrivateHostException()
    { }

    public PrivateHostException(string? message)
        : base(message)
    { }

    public PrivateHostException(string? message, Exception? innerException)
        : base(message, innerException)
    { }

    public string Host { get; init; } = string.Empty;

    /// <summary>
    /// Finds the refusal in an exception. The HTTP client wraps what stops a connection into an exception of its own.
    /// </summary>
    public static PrivateHostException? Find(Exception? exception)
    {
        for (Exception? current = exception; current is not null; current = current.InnerException)
        {
            if (current is PrivateHostException refusal)
                return refusal;
        }

        return null;
    }

    public static PrivateHostException ForHost(string host)
        => new($"The address of the host {host} is not public and {nameof(AzzyBotSettings.AllowedPrivateHosts)} does not list it.") { Host = host };

    public override string ToString()
        => $"{base.ToString()}{Environment.NewLine}{nameof(Host)}: {Host}";
}
