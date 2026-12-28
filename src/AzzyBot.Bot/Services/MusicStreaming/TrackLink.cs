using System;
using System.Diagnostics.CodeAnalysis;
using System.Linq;

namespace AzzyBot.Bot.Services.MusicStreaming;

/// <summary>
/// Reads the link of a track the way Lavalink does.
/// </summary>
internal static class TrackLink
{
    /// <summary>
    /// The HTTP source of Lavalink opens these. It reads the last one like the first.
    /// </summary>
    private static readonly string[] Schemes = ["http://", "https://", "icy://"];

    /// <summary>
    /// Tells a link from the name of a track or a search.
    /// </summary>
    public static bool IsLink(string track)
    {
        ArgumentNullException.ThrowIfNull(track);

        string text = track.TrimStart();

        return Schemes.Any(s => text.StartsWith(s, StringComparison.OrdinalIgnoreCase));
    }

    /// <summary>
    /// Reads the address of a link. Give Lavalink this address and not the text of the user, because it can read the text in another way.
    /// </summary>
    public static bool TryRead(string track, [NotNullWhen(true)] out Uri? link)
    {
        link = null;
        if (!IsLink(track))
            return false;

        string text = track.Trim();
        int separator = text.IndexOf(Uri.SchemeDelimiter, StringComparison.Ordinal);
        string scheme = (text.StartsWith(Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase))
            ? Uri.UriSchemeHttps
            : Uri.UriSchemeHttp;

        if (!Uri.TryCreate(scheme + text[separator..], UriKind.Absolute, out Uri? address))
            return false;

        try
        {
            // Lavalink reads only names in ASCII, so it gets the same name that the bot checks.
            link = (address.HostNameType is UriHostNameType.Dns)
                ? new UriBuilder(address) { Host = address.IdnHost }.Uri
                : address;
        }
        catch (UriFormatException)
        {
            // The name has characters that no host name can have.
            return false;
        }

        return true;
    }
}
