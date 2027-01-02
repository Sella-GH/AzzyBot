#nullable enable

using System;
using System.Net;
using System.Net.Sockets;

namespace SharedCode.Network;

/// <summary>
/// Tells public network addresses from those of the local machine, of private networks and of special use.
/// </summary>
// The networks come from the lists of IANA for special addresses (iana-ipv4-special-registry and iana-ipv6-special-registry, read 2026-12-27).
// Multicast is not in these lists, and it is no public address either. No part of a listed range is let through.
internal static class PublicAddressUtils
{
    /// <summary>
    /// Public IPv6 addresses come only from this range, so loopback, link-local, unique local, multicast, local-use NAT64 and the other ranges outside of it are not listed below.
    /// </summary>
    private static readonly IPNetwork Ipv6GlobalUnicast = IPNetwork.Parse("2000::/3");

    private static readonly IPNetwork[] NonPublicNetworks =
    [
        // This network.
        IPNetwork.Parse("0.0.0.0/8"),
        // Private.
        IPNetwork.Parse("10.0.0.0/8"),
        // Shared between a provider and its customers.
        IPNetwork.Parse("100.64.0.0/10"),
        // Loopback.
        IPNetwork.Parse("127.0.0.0/8"),
        // The internal services of an Azure machine answer on this address.
        IPNetwork.Parse("168.63.129.16/32"),
        // Link-local.
        IPNetwork.Parse("169.254.0.0/16"),
        // Private.
        IPNetwork.Parse("172.16.0.0/12"),
        // Protocol assignments.
        IPNetwork.Parse("192.0.0.0/24"),
        // Documentation.
        IPNetwork.Parse("192.0.2.0/24"),
        // The old relays of 6to4.
        IPNetwork.Parse("192.88.99.0/24"),
        // Private.
        IPNetwork.Parse("192.168.0.0/16"),
        // Benchmarks.
        IPNetwork.Parse("198.18.0.0/15"),
        // Documentation.
        IPNetwork.Parse("198.51.100.0/24"),
        IPNetwork.Parse("203.0.113.0/24"),
        // Multicast, reserved and broadcast.
        IPNetwork.Parse("224.0.0.0/3"),

        // Protocol assignments, Teredo among them.
        IPNetwork.Parse("2001::/23"),
        // Documentation.
        IPNetwork.Parse("2001:db8::/32"),
        // 6to4 turns into an IPv4 address that may be private, and it is deprecated.
        IPNetwork.Parse("2002::/16"),
        // Documentation.
        IPNetwork.Parse("3fff::/20")
    ];

    private static readonly IPNetwork Nat64Network = IPNetwork.Parse("64:ff9b::/96");

    /// <summary>
    /// Whether an address is on the public internet. An IPv4-mapped or NAT64 address counts as the IPv4 address in it.
    /// </summary>
    public static bool IsPublic(IPAddress address)
    {
        IPAddress target = Normalise(address);

        return ((target.AddressFamily is AddressFamily.InterNetwork) || Ipv6GlobalUnicast.Contains(target))
            && !Array.Exists(NonPublicNetworks, network => network.Contains(target));
    }

    /// <summary>
    /// Gives the address that a connection ends at: the IPv4 address inside an IPv4-mapped or NAT64 one, and an IPv6 address without its scope.
    /// </summary>
    public static IPAddress Normalise(IPAddress address)
    {
        ArgumentNullException.ThrowIfNull(address);

        if (address.IsIPv4MappedToIPv6)
            return address.MapToIPv4();

        // A new address from the bytes drops the scope, and an IPv4 address is in no IPv6 network.
        byte[] bytes = address.GetAddressBytes();

        return new((Nat64Network.Contains(address)) ? bytes[12..] : bytes);
    }
}
