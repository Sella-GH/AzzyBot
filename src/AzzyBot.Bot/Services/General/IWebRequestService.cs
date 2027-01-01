using System;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.General;
#if DEBUG
using AzzyBot.Bot.Structs.General;
#endif

namespace AzzyBot.Bot.Services.General;

internal interface IWebRequestService
{
    /// <summary>
    /// Asks each address once and returns those that refuse the key. An address that fails for another reason is only logged.
    /// </summary>
    Task<IReadOnlyList<Uri>> CheckForApiPermissionsAsync(IReadOnlyList<Uri> urls, IReadOnlyDictionary<string, string> headers, CancellationToken cancellationToken = default);
    Task DeleteAsync(Uri uri, IReadOnlyDictionary<string, string>? headers = null, WebRequestOptions? options = null, CancellationToken cancellationToken = default);
    Task<string> DownloadAsync(Uri url, string downloadPath, IReadOnlyDictionary<string, string>? headers = null, WebRequestOptions? options = null, CancellationToken cancellationToken = default);
    Task<AzzyIpAddresses> GetIpAddressesAsync(CancellationToken cancellationToken = default);
    Task<long> GetPingAsync(Uri uri, CancellationToken cancellationToken = default);
    Task<string?> GetWebAsync(Uri url, IReadOnlyDictionary<string, string>? headers = null, WebRequestOptions? options = null, CancellationToken cancellationToken = default);
#if DEBUG
    Task<AzzyDebugWebRequest> DebugGetWebAsync(Uri url, CancellationToken cancellationToken = default);
#endif
    Task PostWebAsync(Uri url, string? content = null, IReadOnlyDictionary<string, string>? headers = null, WebRequestOptions? options = null, CancellationToken cancellationToken = default);
    Task PutWebAsync(Uri url, string? content = null, IReadOnlyDictionary<string, string>? headers = null, WebRequestOptions? options = null, CancellationToken cancellationToken = default);
    Task<string?> UploadAsync(Uri url, string file, string fileName, string filePath, IReadOnlyDictionary<string, string>? headers = null, WebRequestOptions? options = null, CancellationToken cancellationToken = default);
}
