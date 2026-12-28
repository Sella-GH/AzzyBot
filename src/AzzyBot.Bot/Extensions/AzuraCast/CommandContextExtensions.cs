using System;
using System.Globalization;
using System.Linq;

using DSharpPlus.Commands;

namespace AzzyBot.Bot.Extensions.AzuraCast;

internal static class CommandContextExtensions
{
    /// <summary>
    /// The name of the option in which a command names an AzuraCast station.
    /// </summary>
    public const string StationOptionName = "station";

    extension(CommandContext context)
    {
        /// <summary>
        /// Reads the number of the station that the command names, or <see langword="null"/> when it names none.
        /// </summary>
        public int? ReadStationOption()
        {
            ArgumentNullException.ThrowIfNull(context);

            object? value = context.Arguments.SingleOrDefault(static o => string.Equals(o.Key.Name, StationOptionName, StringComparison.Ordinal)).Value;

            return (value is null) ? null : Convert.ToInt32(value, CultureInfo.InvariantCulture);
        }
    }
}
