using System;

using AzzyBot.Core.Services.General;
using AzzyBot.Data.Entities;

namespace AzzyBot.Bot.Services.AzuraCast;

/// <summary>
/// The decrypted address of an AzuraCast instance and the key that a request to it uses.
/// </summary>
public readonly record struct AzuraCastAccess(Uri BaseUrl, string ApiKey)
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
}
