using System;
using System.Collections.Generic;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.General;
#if DEBUG
using AzzyBot.Bot.Structs.General;
#endif

namespace AzzyBot.Bot.Services.General;

public interface IWebRequestService
{
    Task<IReadOnlyList<bool>> CheckForApiPermissionsAsync(IReadOnlyList<Uri> urls, IReadOnlyDictionary<string, string> headers);
    Task DeleteAsync(Uri uri, IReadOnlyDictionary<string, string>? headers = null, bool acceptJson = false, bool useCache = false);
    Task<string> DownloadAsync(Uri url, string downloadPath, IReadOnlyDictionary<string, string>? headers = null, bool acceptJson = false, bool acceptImage = false, bool useCache = false);
    Task<AzzyIpAddresses> GetIpAddressesAsync();
    Task<long> GetPingAsync(Uri uri);
    Task<string?> GetWebAsync(Uri url, IReadOnlyDictionary<string, string>? headers = null, bool acceptJson = false, bool useCache = false, bool logFailure = true);
#if DEBUG
    Task<AzzyDebugWebRequest> DebugGetWebAsync(Uri url);
#endif
    Task PostWebAsync(Uri url, string? content = null, IReadOnlyDictionary<string, string>? headers = null, bool acceptJson = false, bool useCache = false);
    Task PutWebAsync(Uri url, string? content = null, IReadOnlyDictionary<string, string>? headers = null, bool acceptJson = false, bool useCache = false);
    Task<string?> UploadAsync(Uri url, string file, string fileName, string filePath, IReadOnlyDictionary<string, string>? headers = null, bool acceptJson = false, bool useCache = false);
}
