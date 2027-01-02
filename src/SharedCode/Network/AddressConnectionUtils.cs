#nullable enable

using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Net;
using System.Net.Sockets;
using System.Threading;
using System.Threading.Tasks;

namespace SharedCode.Network;

/// <summary>
/// Connects to addresses that the caller has resolved and checked. It never resolves a name, because the next answer for the name can be another address.
/// </summary>
internal static class AddressConnectionUtils
{
    /// <summary>
    /// Opens a TCP connection to the first of the addresses that answers, tried in their order, with <see cref="Socket.NoDelay"/> set.
    /// </summary>
    /// <returns>A stream that owns the socket, so disposing of the stream closes the connection.</returns>
    /// <exception cref="SocketException">No address answers. Its message can name an address.</exception>
    /// <exception cref="ArgumentException">There is no address to try.</exception>
    public static Task<NetworkStream> ConnectAsync(IReadOnlyList<IPAddress> addresses, int port, CancellationToken token)
    {
        ArgumentNullException.ThrowIfNull(addresses);

        return ConnectCoreAsync([.. addresses], port, token);
    }

    [SuppressMessage("Reliability", "CA2000:Dispose objects before losing scope", Justification = "The returned stream owns the socket, and the finally block disposes of it when no stream is returned (2027-01-02).")]
    private static async Task<NetworkStream> ConnectCoreAsync(IPAddress[] addresses, int port, CancellationToken token)
    {
        // One socket for IPv6 and IPv4 addresses, where the system has IPv6.
        Socket socket = new(SocketType.Stream, ProtocolType.Tcp);
        bool isConnected = false;
        try
        {
            socket.NoDelay = true;
            await socket.ConnectAsync(addresses, port, token);
            isConnected = true;

            return new(socket, ownsSocket: true);
        }
        finally
        {
            if (!isConnected)
                socket.Dispose();
        }
    }
}
