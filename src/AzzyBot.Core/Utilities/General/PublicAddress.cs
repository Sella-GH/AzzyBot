using System;
using System.Linq;
using System.Net;
using System.Net.Sockets;

namespace AzzyBot.Core.Utilities.General;

/// <summary>
/// Tells whether an IP address belongs to the public internet.
/// </summary>
public static class PublicAddress
{
    /// <summary>
    /// Public IPv6 addresses come only from this range, so loopback, link-local, unique local and multicast addresses are outside of it.
    /// </summary>
    private static readonly IPNetwork Ipv6GlobalUnicast = IPNetwork.Parse("2000::/3");

    /// <summary>
    /// The last four bytes are an IPv4 address, and the connection ends there.
    /// </summary>
    private static readonly IPNetwork Ipv6Nat64 = IPNetwork.Parse("64:ff9b::/96");

    /// <summary>
    /// The four bytes after the prefix are an IPv4 address, and the connection ends there.
    /// </summary>
    private static readonly IPNetwork Ipv6SixToFour = IPNetwork.Parse("2002::/16");

    /// <summary>
    /// The entries of the IANA special-purpose address registries that are not globally reachable.
    /// </summary>
    private static readonly IPNetwork[] NotPublic =
    [
        IPNetwork.Parse("0.0.0.0/8"),
        IPNetwork.Parse("10.0.0.0/8"),
        IPNetwork.Parse("100.64.0.0/10"),
        IPNetwork.Parse("127.0.0.0/8"),
        IPNetwork.Parse("169.254.0.0/16"),
        IPNetwork.Parse("172.16.0.0/12"),
        IPNetwork.Parse("192.0.0.0/24"),
        IPNetwork.Parse("192.0.2.0/24"),
        IPNetwork.Parse("192.88.99.0/24"),
        IPNetwork.Parse("192.168.0.0/16"),
        IPNetwork.Parse("198.18.0.0/15"),
        IPNetwork.Parse("198.51.100.0/24"),
        IPNetwork.Parse("203.0.113.0/24"),
        IPNetwork.Parse("224.0.0.0/4"),
        IPNetwork.Parse("240.0.0.0/4"),
        // The internal services of an Azure machine answer on this address.
        IPNetwork.Parse("168.63.129.16/32"),
        IPNetwork.Parse("2001::/23"),
        IPNetwork.Parse("2001:db8::/32"),
        IPNetwork.Parse("3fff::/20")
    ];

    public static bool IsPublic(IPAddress address)
    {
        ArgumentNullException.ThrowIfNull(address);

        if (address.AddressFamily is AddressFamily.InterNetworkV6)
        {
            if (address.IsIPv4MappedToIPv6)
                return IsPublic(address.MapToIPv4());

            byte[] bytes = address.GetAddressBytes();
            if (Ipv6Nat64.Contains(address))
                return IsPublic(new IPAddress(bytes.AsSpan(12, 4)));

            if (Ipv6SixToFour.Contains(address))
                return IsPublic(new IPAddress(bytes.AsSpan(2, 4)));

            if (!Ipv6GlobalUnicast.Contains(address))
                return false;
        }

        return !NotPublic.Any(n => n.Contains(address));
    }
}
