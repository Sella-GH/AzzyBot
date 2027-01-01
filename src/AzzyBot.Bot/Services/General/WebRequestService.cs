using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Net.Mime;
using System.Net.NetworkInformation;
using System.Net.Quic;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.General;
using AzzyBot.Bot.Resources;
using AzzyBot.Bot.Serialization.General;
#if DEBUG
using AzzyBot.Bot.Structs.General;
#endif
using AzzyBot.Core.Utilities.General;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Services.General;

internal sealed class WebRequestService : IWebRequestService
{
    private readonly IHttpClientFactory _factory;
    private readonly ILogger<WebRequestService> _logger;
    private readonly TimeProvider _timeProvider;
    private readonly IPrivateHostGuard _privateHostGuard;
    private const string MediaTypeJson = MediaTypeNames.Application.Json;
    private const int MaxRetries = 7;
    private const double MaxRetryDelaySeconds = 60;
    private static readonly string HttpClientName = SoftwareSharedUtils.GetAppName;

    public WebRequestService(IHttpClientFactory factory, ILogger<WebRequestService> logger, TimeProvider timeProvider, IPrivateHostGuard privateHostGuard)
    {
        _factory = factory;
        _logger = logger;
        _timeProvider = timeProvider;
        _privateHostGuard = privateHostGuard;

        _logger.Http3QuicSupport(QuicConnection.IsSupported);
    }

    public Task<IReadOnlyList<Uri>> CheckForApiPermissionsAsync(IReadOnlyList<Uri> urls, IReadOnlyDictionary<string, string> headers, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(urls);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(urls.Count, nameof(urls));

        return CheckForApiPermissionsCoreAsync(urls, headers, cancellationToken);
    }

    private async Task<IReadOnlyList<Uri>> CheckForApiPermissionsCoreAsync(IReadOnlyList<Uri> urls, IReadOnlyDictionary<string, string> headers, CancellationToken cancellationToken)
    {
        using HttpClient client = _factory.CreateClient(HttpClientName);

        List<Uri> refused = [with(urls.Count)];
        foreach (Uri url in urls)
        {
            try
            {
                using HttpRequestMessage request = new(HttpMethod.Get, url);
                WebRequestOptions options = new() { AcceptJson = true };
                PrepareRequests(request, headers, options);

                using HttpResponseMessage response = await client.SendAsync(request, cancellationToken);

                // Every other failure, such as an error of the server, says nothing about the permissions of the key.
                if (response.StatusCode is HttpStatusCode.Unauthorized or HttpStatusCode.Forbidden)
                {
                    refused.Add(url);
                }
                else
                {
                    response.EnsureSuccessStatusCode();
                }
            }
            catch (Exception exception) when (exception is HttpRequestException or InvalidOperationException || (exception is OperationCanceledException && !cancellationToken.IsCancellationRequested))
            {
                _logger.ApiPermissionUnknown(url, exception.Message);
            }
        }

        return refused;
    }

    public async Task DeleteAsync(Uri uri, IReadOnlyDictionary<string, string>? headers = null, WebRequestOptions? options = null, CancellationToken cancellationToken = default)
    {
        options ??= new();

        using HttpClient client = _factory.CreateClient(HttpClientName);

        try
        {
            using HttpRequestMessage request = new(HttpMethod.Delete, uri);
            PrepareRequests(request, headers, options);

            using HttpResponseMessage response = await client.SendAsync(request, cancellationToken);
            if (response.IsSuccessStatusCode)
                return;

            _logger.WebRequestFailed(HttpMethod.Delete, response.ReasonPhrase ?? string.Empty, uri);
        }
        catch (InvalidOperationException)
        {
            _logger.WebInvalidUri(uri);
            throw;
        }
        catch (Exception exception) when (exception is HttpRequestException || (exception is OperationCanceledException && !cancellationToken.IsCancellationRequested))
        {
            _logger.WebRequestFailed(HttpMethod.Delete, exception.Message, uri);
            throw;
        }
    }

    public async Task<string> DownloadAsync(Uri url, string downloadPath, IReadOnlyDictionary<string, string>? headers = null, WebRequestOptions? options = null, CancellationToken cancellationToken = default)
    {
        options ??= new();

        try
        {
            using HttpClient client = _factory.CreateClient(HttpClientName);
            using AzzyRetriedResponse result = await SendGetWithRetryAsync(client, url, headers, options, cancellationToken);
            HttpResponseMessage response = result.Response;
            response.EnsureSuccessStatusCode();

            string contentType = response.Content.Headers.ContentType?.MediaType ?? string.Empty;
            if (options.AcceptImage)
            {
                downloadPath += contentType switch
                {
                    "image/jpeg" or "image/jpg" => ".jpg",
                    "image/png" => ".png",
                    "image/gif" => ".gif",
                    "image/bmp" => ".bmp",
                    "image/tiff" => ".tiff",
                    "image/webp" => ".webp",
                    _ => string.Empty
                };
            }

            await using Stream contentStream = await response.Content.ReadAsStreamAsync(cancellationToken);
            await using FileStream fileStream = new(downloadPath, FileMode.Create, FileAccess.Write, FileShare.None);
            await contentStream.CopyToAsync(fileStream, cancellationToken);

            return downloadPath;
        }
        catch (InvalidOperationException)
        {
            _logger.WebInvalidUri(url);
            throw;
        }
        catch (Exception exception) when (exception is HttpRequestException || (exception is OperationCanceledException && !cancellationToken.IsCancellationRequested))
        {
            _logger.WebRequestFailed(HttpMethod.Get, exception.Message, url);
            throw;
        }
    }

    public async Task<AzzyIpAddresses> GetIpAddressesAsync(CancellationToken cancellationToken = default)
    {
        using HttpClient client = _factory.CreateClient(HttpClientName);

        string[] addresses = await Task.WhenAll(GetIpAddressAsync(client, UriStrings.GetIpv4Uri, "IPv4", cancellationToken), GetIpAddressAsync(client, UriStrings.GetIpv6Uri, "IPv6", cancellationToken));

        return new(addresses[0], addresses[1]);
    }

    public Task<long> GetPingAsync(Uri uri, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(uri);

        return GetPingCoreAsync(uri, cancellationToken);
    }

    private async Task<long> GetPingCoreAsync(Uri uri, CancellationToken cancellationToken)
    {
        try
        {
            IReadOnlyList<IPAddress> addresses = await _privateHostGuard.ResolveAsync(uri.IdnHost, cancellationToken: cancellationToken);

            using Ping ping = new();
            PingReply reply = await ping.SendPingAsync(addresses[0], TimeSpan.FromMilliseconds(1000), cancellationToken: cancellationToken);

            return reply.RoundtripTime;
        }
        catch (InvalidOperationException)
        {
            _logger.WebInvalidUri(uri);
            throw;
        }
        catch (Exception exception) when (exception is PingException or SocketException or HttpRequestException || (exception is OperationCanceledException && !cancellationToken.IsCancellationRequested))
        {
            _logger.WebRequestFailed(HttpMethod.Get, exception.Message, uri);
            throw;
        }
    }

    public async Task<string?> GetWebAsync(Uri url, IReadOnlyDictionary<string, string>? headers = null, WebRequestOptions? options = null, CancellationToken cancellationToken = default)
    {
        options ??= new();

        try
        {
            using HttpClient client = _factory.CreateClient(HttpClientName);
            using AzzyRetriedResponse result = await SendGetWithRetryAsync(client, url, headers, options, cancellationToken);
            HttpStatusCode status = result.Response.StatusCode;
            string responseContent = await result.Response.Content.ReadAsStringAsync(cancellationToken);

            int statusCode = Convert.ToInt32(status, CultureInfo.InvariantCulture);
            return statusCode switch
            {
                >= 100 and <= 199 => null,
                >= 200 and <= 399 => responseContent,
                >= 400 and <= 499 when options.ThrowsOnClientError && status is not (HttpStatusCode.Unauthorized or HttpStatusCode.Forbidden) => throw new HttpRequestException(string.Create(CultureInfo.InvariantCulture, $"Server refused the request: {statusCode}."), inner: null, status),
                >= 400 and <= 499 => null,
                >= 500 => throw new HttpRequestException(string.Create(CultureInfo.InvariantCulture, $"Server returned an error: {statusCode}."), inner: null, status),
                _ => throw new HttpRequestException(string.Create(CultureInfo.InvariantCulture, $"Unexpected status code: {statusCode}."), inner: null, status)
            };
        }
        catch (InvalidOperationException)
        {
            _logger.WebInvalidUri(url);
            throw;
        }
        catch (Exception exception)
        {
            if (options.LogFailure && !cancellationToken.IsCancellationRequested)
                _logger.WebRequestFailed(HttpMethod.Get, exception.Message, url);

            throw;
        }
    }

#if DEBUG
    public async Task<AzzyDebugWebRequest> DebugGetWebAsync(Uri url, CancellationToken cancellationToken = default)
    {
        try
        {
            using HttpClient client = _factory.CreateClient(HttpClientName);
            WebRequestOptions options = new() { AcceptJson = true };
            using AzzyRetriedResponse result = await SendGetWithRetryAsync(client, url, headers: null, options, cancellationToken);
            string responseContent = await result.Response.Content.ReadAsStringAsync(cancellationToken);

            return new()
            {
                RequestUri = url,
                Method = HttpMethod.Get,
                HttpVersion = result.Response.Version,
                StatusCode = result.Response.StatusCode,
                RequestHeaders = result.RequestHeaders,
                ResponseHeaders = result.Response.Headers,
                Retries = result.Retries,
                Content = responseContent
            };
        }
        catch (InvalidOperationException)
        {
            _logger.WebInvalidUri(url);
            throw;
        }
        catch (Exception exception)
        {
            if (!cancellationToken.IsCancellationRequested)
                _logger.WebRequestFailed(HttpMethod.Get, exception.Message, url);

            throw;
        }
    }
#endif

    public async Task PostWebAsync(Uri url, string? content = null, IReadOnlyDictionary<string, string>? headers = null, WebRequestOptions? options = null, CancellationToken cancellationToken = default)
    {
        options ??= new();

        try
        {
            using HttpClient client = _factory.CreateClient(HttpClientName);
            using HttpContent httpContent = new StringContent(content ?? string.Empty, Encoding.UTF8, MediaTypeJson);
            using HttpRequestMessage request = new(HttpMethod.Post, url)
            {
                Content = httpContent
            };

            PrepareRequests(request, headers, options);

            using HttpResponseMessage response = await client.SendAsync(request, cancellationToken);
            if (response.IsSuccessStatusCode)
                return;

            throw new HttpRequestException(response.ReasonPhrase);
        }
        catch (InvalidOperationException)
        {
            _logger.WebInvalidUri(url);
            throw;
        }
        catch (Exception exception) when (exception is HttpRequestException || (exception is OperationCanceledException && !cancellationToken.IsCancellationRequested))
        {
            _logger.WebRequestFailed(HttpMethod.Post, exception.Message, url);
            throw;
        }
    }

    public async Task PutWebAsync(Uri url, string? content = null, IReadOnlyDictionary<string, string>? headers = null, WebRequestOptions? options = null, CancellationToken cancellationToken = default)
    {
        options ??= new();

        try
        {
            using HttpClient client = _factory.CreateClient(HttpClientName);
            using HttpContent httpContent = new StringContent(content ?? string.Empty, Encoding.UTF8, MediaTypeJson);
            using HttpRequestMessage request = new(HttpMethod.Put, url)
            {
                Content = httpContent
            };

            PrepareRequests(request, headers, options);

            using HttpResponseMessage response = await client.SendAsync(request, cancellationToken);
            if (response.IsSuccessStatusCode)
                return;

            _logger.WebRequestFailed(HttpMethod.Put, response.ReasonPhrase ?? string.Empty, url);
        }
        catch (InvalidOperationException)
        {
            _logger.WebInvalidUri(url);
            throw;
        }
        catch (Exception exception) when (exception is HttpRequestException || (exception is OperationCanceledException && !cancellationToken.IsCancellationRequested))
        {
            _logger.WebRequestFailed(HttpMethod.Put, exception.Message, url);
            throw;
        }
    }

    public async Task<string?> UploadAsync(Uri url, string file, string fileName, string filePath, IReadOnlyDictionary<string, string>? headers = null, WebRequestOptions? options = null, CancellationToken cancellationToken = default)
    {
        options ??= new();

        try
        {
            byte[] fileBytes = await File.ReadAllBytesAsync(file, cancellationToken);
            string base64String = Convert.ToBase64String(fileBytes);
            string json = JsonSerializer.Serialize(new($"{filePath}/{fileName}", base64String), JsonSourceGen.Default.AzuraFileUpload);

            using HttpClient client = _factory.CreateClient(HttpClientName);
            using HttpContent httpContent = new StringContent(json, Encoding.UTF8, MediaTypeJson);
            using HttpRequestMessage request = new(HttpMethod.Post, url)
            {
                Content = httpContent
            };

            PrepareRequests(request, headers, options);

            using HttpResponseMessage response = await client.SendAsync(request, cancellationToken);
            if (response.IsSuccessStatusCode)
                return await response.Content.ReadAsStringAsync(cancellationToken);

            if (response.StatusCode is not (HttpStatusCode.Unauthorized or HttpStatusCode.Forbidden))
                throw new HttpRequestException($"Server did not take the upload: {response.StatusCode:D}.", inner: null, response.StatusCode);

            _logger.WebRequestFailed(HttpMethod.Post, response.ReasonPhrase ?? string.Empty, url);

            return null;
        }
        catch (InvalidOperationException)
        {
            _logger.WebInvalidUri(url);
            throw;
        }
        catch (Exception exception) when (exception is HttpRequestException || (exception is OperationCanceledException && !cancellationToken.IsCancellationRequested))
        {
            _logger.WebRequestFailed(HttpMethod.Post, exception.Message, url);
            throw;
        }
    }

    private async Task<string> GetIpAddressAsync(HttpClient client, string uri, string family, CancellationToken cancellationToken)
    {
        try
        {
            return await client.GetStringAsync(new Uri(uri), cancellationToken);
        }
        catch (Exception exception) when (exception is HttpRequestException || (exception is OperationCanceledException && !cancellationToken.IsCancellationRequested))
        {
            _logger.WebRequestFailed(HttpMethod.Get, $"Failed to get {family} address", new(uri));

            return string.Empty;
        }
    }

    private async Task<AzzyRetriedResponse> SendGetWithRetryAsync(HttpClient client, Uri url, IReadOnlyDictionary<string, string>? headers, WebRequestOptions options, CancellationToken cancellationToken)
    {
        int retries = 0;
        while (true)
        {
            using HttpRequestMessage request = new(HttpMethod.Get, url);
            PrepareRequests(request, headers, options);

            HttpResponseMessage response = await client.SendAsync(request, cancellationToken);
            if (response.StatusCode is not HttpStatusCode.TooManyRequests || retries is >= MaxRetries)
                return new(response, request.Headers, retries);

            TimeSpan delay;
            using (response)
            {
                delay = GetRetryDelay(response, retries);
                _logger.BotRatelimited(url, delay.TotalSeconds);
            }

            await Task.Delay(delay, _timeProvider, cancellationToken);
            retries++;
        }
    }

    private TimeSpan GetRetryDelay(HttpResponseMessage response, int retries)
    {
        RetryConditionHeaderValue? retryAfter = response.Headers.RetryAfter;
        TimeSpan? requested = retryAfter?.Delta ?? (retryAfter?.Date - _timeProvider.GetUtcNow());
        double seconds = requested?.TotalSeconds ?? double.Pow(2, retries);

        return TimeSpan.FromSeconds(double.Clamp(seconds, 0, MaxRetryDelaySeconds));
    }

    private static void PrepareRequests(HttpRequestMessage request, IReadOnlyDictionary<string, string>? headers, WebRequestOptions options)
    {
        // HTTP/3 opens its connections without the check of the address, so no request may change to it.
        request.Version = HttpVersion.Version20;
        request.VersionPolicy = HttpVersionPolicy.RequestVersionOrLower;

        if (options.AcceptImage && options.AcceptJson)
            throw new ArgumentException("Cannot accept both image and JSON content types.", nameof(options));

        // Manual to allow all image types.
        if (options.AcceptImage)
            request.Headers.Accept.Add(new("image/*"));

        if (options.AcceptJson)
            request.Headers.Accept.Add(new(MediaTypeJson));

        if (!options.UseCache)
        {
            request.Headers.CacheControl = new() { NoCache = true };
            request.Headers.Pragma.Add(new("no-cache"));
        }

        if (headers is null)
            return;

        foreach (KeyValuePair<string, string> header in headers)
        {
            request.Headers.Add(header.Key, header.Value);
        }
    }
}
