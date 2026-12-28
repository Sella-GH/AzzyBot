using System;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Runtime.InteropServices;

namespace AzzyBot.Bot.Structs.General;

[StructLayout(LayoutKind.Auto)]
internal readonly record struct AzzyDebugWebRequest
{
    public required Uri RequestUri { get; init; }
    public required HttpMethod Method { get; init; }
    public required Version HttpVersion { get; init; }
    public required HttpStatusCode StatusCode { get; init; }
    public required HttpRequestHeaders RequestHeaders { get; init; }
    public required HttpResponseHeaders ResponseHeaders { get; init; }
    public required int Retries { get; init; }
    public string? Content { get; init; }
}
