using System.Globalization;

namespace AzzyBot.Core.Constants;

public static class CultureConstants
{
    /// <summary>
    /// The culture for text that people read, such as embeds, replies and the dates a user types.
    /// </summary>
    public static readonly CultureInfo UserText = CultureInfo.GetCultureInfo("en-GB");
}
