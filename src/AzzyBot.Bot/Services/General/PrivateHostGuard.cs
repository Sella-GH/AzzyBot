using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Sockets;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Settings;
using AzzyBot.Core.Utilities.General;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Services.General;

/// <summary>
/// Refuses connections to addresses that are not public, unless the settings list the host.
/// </summary>
/// <remarks>
/// The administrators of a server choose the address of their AzuraCast instance, and its answers can lead to further ones.
/// Without this check they could reach the network in which the bot runs.
/// </remarks>
internal sealed class PrivateHostGuard : IPrivateHostGuard
{
    /// <summary>
    /// A foreign server can lead the bot to any number of names, and they must not flood the notification channel.
    /// The log has no such limit, so that the operator finds every refused host there.
    /// </summary>
    private const int MaxNotifiedHosts = 25;

    /// <summary>
    /// A name can have any number of addresses, and a message to Discord has a limited length.
    /// </summary>
    private const int MaxReportedAddresses = 5;

    private readonly ILogger<PrivateHostGuard> _logger;
    private readonly IDiscordBotService _botService;
    private readonly ulong _notificationChannelId;
    private readonly HashSet<IPAddress> _allowedAddresses = [];
    private readonly HashSet<string> _allowedNames = [with(StringComparer.OrdinalIgnoreCase)];
    private readonly ConcurrentDictionary<string, bool> _loggedHosts = [with(StringComparer.OrdinalIgnoreCase)];
    private readonly ConcurrentDictionary<string, bool> _notifiedHosts = [with(StringComparer.OrdinalIgnoreCase)];

    public PrivateHostGuard(ILogger<PrivateHostGuard> logger, IOptions<AzzyBotSettings> settings, IDiscordBotService botService)
    {
        ArgumentNullException.ThrowIfNull(settings);

        _logger = logger;
        _botService = botService;
        _notificationChannelId = settings.Value.NotificationChannelId;

        foreach (string host in settings.Value.AllowedPrivateHosts)
        {
            if (IPAddress.TryParse(host, out IPAddress? address))
            {
                _allowedAddresses.Add(Unmap(address));
            }
            else
            {
                // The same form that a request has, also for a name with letters outside of ASCII.
                UriBuilder builder = new(Uri.UriSchemeHttp, host);
                _allowedNames.Add(NormalizeName(builder.Uri.IdnHost));
            }
        }
    }

    public ValueTask<Stream> ConnectAsync(SocketsHttpConnectionContext context, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(context);

        return ConnectCoreAsync(context.DnsEndPoint, cancellationToken);
    }

    public Task<IReadOnlyList<IPAddress>> ResolveAsync(string host, bool reportsRefusal = true, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(host);

        return ResolveCoreAsync(host, reportsRefusal, cancellationToken);
    }

    [SuppressMessage("Reliability", "CA2000:Dispose objects before losing scope", Justification = "The returned stream owns the socket (2026-12-28).")]
    private async ValueTask<Stream> ConnectCoreAsync(DnsEndPoint endPoint, CancellationToken cancellationToken)
    {
        // Connect to the checked addresses and never to the name again, because the next answer for it can be another one.
        IReadOnlyList<IPAddress> addresses = await ResolveAsync(endPoint.Host, cancellationToken: cancellationToken);

        Socket socket = new(SocketType.Stream, ProtocolType.Tcp) { NoDelay = true };
        bool isConnected = false;
        try
        {
            await socket.ConnectAsync([.. addresses], endPoint.Port, cancellationToken);
            isConnected = true;

            return new NetworkStream(socket, ownsSocket: true);
        }
        finally
        {
            if (!isConnected)
                socket.Dispose();
        }
    }

    private async Task<IReadOnlyList<IPAddress>> ResolveCoreAsync(string host, bool reportsRefusal, CancellationToken cancellationToken)
    {
        IPAddress[] addresses = (IPAddress.TryParse(host, out IPAddress? address))
            ? [address]
            : await Dns.GetHostAddressesAsync(host, cancellationToken);

        if (_allowedNames.Contains(NormalizeName(host)))
            return addresses;

        IPAddress[] refused = [.. addresses.Where(a => !PublicAddress.IsPublic(a) && !_allowedAddresses.Contains(Unmap(a)))];
        if (refused.Length is 0)
            return addresses;

        if (reportsRefusal)
            await ReportRefusalAsync(host, refused);

        throw PrivateHostException.ForHost(host);
    }

    private static string NormalizeName(string host)
        => host.TrimEnd('.');

    private static IPAddress Unmap(IPAddress address)
        => (address.IsIPv4MappedToIPv6) ? address.MapToIPv4() : address;

    private async Task ReportRefusalAsync(string host, IReadOnlyList<IPAddress> refused)
    {
        string addresses = string.Join(", ", refused.Take(MaxReportedAddresses).Select(Unmap));
        if (_loggedHosts.TryAdd(host, value: true))
            _logger.PrivateHostRefused(host, addresses, nameof(AzzyBotSettings.AllowedPrivateHosts));

        if (_notifiedHosts.Count is >= MaxNotifiedHosts || !_notifiedHosts.TryAdd(host, value: true))
            return;

        bool sent = await _botService.SendMessageAsync(_notificationChannelId, $"I did not connect to `{host}`, because it leads to an address that is not public: `{addresses}`. If an AzuraCast instance that I should use runs there, add the IP address to `{nameof(AzzyBotSettings.AllowedPrivateHosts)}` in the settings file and restart me. Add the name instead only if you control its DNS, because whoever does can point it at any address in my network.");

        // Nobody has read a message that was not sent, so the next refusal reports it again.
        if (!sent)
            _notifiedHosts.TryRemove(host, out _);
    }
}
