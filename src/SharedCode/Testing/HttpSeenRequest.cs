#nullable enable

using System;
using System.Collections.Generic;
using System.Net;
using System.Net.Http;

namespace SharedCode.Testing;

/// <summary>
/// A request as the fake server saw it: the method, the URI, the headers of the request and its content, the body bytes and the HTTP version it asked for.
/// </summary>
/// <param name="method">The HTTP method.</param>
/// <param name="uri">The absolute URI.</param>
/// <param name="headers">The headers, the values of one header joined with a comma.</param>
/// <param name="body">The body bytes, empty for a request without content.</param>
/// <param name="version">The HTTP version the request asked for, or <see langword="null"/> for HTTP/1.1.</param>
/// <param name="versionPolicy">The policy for that version, or <see langword="null"/> for the default.</param>
internal sealed class HttpSeenRequest(HttpMethod method, Uri uri, IReadOnlyDictionary<string, string> headers, byte[] body, Version? version = null, HttpVersionPolicy? versionPolicy = null)
{
    public HttpMethod Method { get; } = method;
    public Uri Uri { get; } = uri;
    public IReadOnlyDictionary<string, string> Headers { get; } = headers;
    public byte[] Body { get; } = body;
    public Version Version { get; } = version ?? HttpVersion.Version11;
    public HttpVersionPolicy VersionPolicy { get; } = versionPolicy ?? HttpVersionPolicy.RequestVersionOrLower;

    public string? Header(string name)
        => (Headers.TryGetValue(name, out string? value)) ? value : null;

    public bool IsAtHost(string host)
        => string.Equals(Uri.Host, host, StringComparison.Ordinal);
}
