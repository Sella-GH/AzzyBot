using System;
using System.Diagnostics.CodeAnalysis;
using System.Linq;

using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;

namespace AzzyBot.Data.Extensions.General;

[SuppressMessage("Design", "CA1034:Nested types should not be visible", Justification = "https://github.com/dotnet/sdk/issues/51681")]
public static class AzuraCastEntityExtensions
{
    extension(AzuraCastEntity azuraCast)
    {
        /// <summary>
        /// Says whether the address leads to the stored instance, by its scheme, host and port.
        /// </summary>
        public bool HasAddress(Uri url)
            => FormattingSharedUtils.SanitizeUri(new(Crypto.Decrypt(azuraCast.BaseUrl))) == FormattingSharedUtils.SanitizeUri(url);

        /// <summary>
        /// Stores the address. A new one deletes the API keys of the stations, which belong to the old one.
        /// </summary>
        /// <param name="url">The address, with the stations of the instance loaded.</param>
        /// <param name="apiKey">The administrator key that comes with the address. A new address needs one.</param>
        /// <returns>How many keys of stations were deleted.</returns>
        /// <exception cref="ArgumentException">The address is new and has no key.</exception>
        public int ChangeAddress(Uri url, string? apiKey)
        {
            ArgumentNullException.ThrowIfNull(url);

            int deletedStationKeys = 0;
            if (!azuraCast.HasAddress(url))
            {
                ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
                foreach (AzuraCastStationEntity station in azuraCast.Stations.Where(static s => !string.IsNullOrEmpty(s.ApiKey)))
                {
                    station.ApiKey = string.Empty;
                    deletedStationKeys++;
                }
            }

            azuraCast.BaseUrl = Crypto.Encrypt(url.OriginalString);

            return deletedStationKeys;
        }
    }
}
