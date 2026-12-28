using System;
using System.Diagnostics.CodeAnalysis;
using System.Text;

using AzzyBot.Core.Services.General;
using AzzyBot.Data.Entities;

namespace AzzyBot.Bot.Services.AzuraCast;

/// <summary>
/// The decrypted address of an AzuraCast instance and the key that a request to it uses.
/// </summary>
internal readonly record struct AzuraCastAccess(Uri BaseUrl, string ApiKey)
{
    /// <summary>
    /// Gives the access with the administrator key of the instance.
    /// </summary>
    public static AzuraCastAccess ForInstance(AzuraCastEntity azuraCast)
    {
        ArgumentNullException.ThrowIfNull(azuraCast);

        return new(new(Crypto.Decrypt(azuraCast.BaseUrl)), Crypto.Decrypt(azuraCast.AdminApiKey));
    }

    /// <summary>
    /// Gives the access with the key of the station, or with the administrator key when the station has none.
    /// </summary>
    public static AzuraCastAccess ForStation(AzuraCastEntity azuraCast, AzuraCastStationEntity station)
    {
        ArgumentNullException.ThrowIfNull(azuraCast);
        ArgumentNullException.ThrowIfNull(station);

        string apiKey = (string.IsNullOrEmpty(station.ApiKey))
            ? Crypto.Decrypt(azuraCast.AdminApiKey)
            : Crypto.Decrypt(station.ApiKey);

        return new(new(Crypto.Decrypt(azuraCast.BaseUrl)), apiKey);
    }

    /// <summary>
    /// Leaves both values out of the text of the record, because the key is a secret and the address is stored encrypted.
    /// </summary>
    [SuppressMessage("Performance", "CA1822:Mark members as static", Justification = "The compiler asks for exactly this signature (2026-12-28).")]
    [SuppressMessage("Design", "MA0038:Make method static", Justification = "The compiler asks for exactly this signature (2026-12-28).")]
    [SuppressMessage("Style", "IDE0060:Remove unused parameter", Justification = "The compiler asks for exactly this signature (2026-12-28).")]
    private bool PrintMembers(StringBuilder builder)
        => false;
}
