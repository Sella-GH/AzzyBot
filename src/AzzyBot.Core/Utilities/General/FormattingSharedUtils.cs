using System;
using System.Diagnostics.CodeAnalysis;
using System.Text;

using AzzyBot.Core.Enums.General;

namespace AzzyBot.Core.Utilities.General;

public static class FormattingSharedUtils
{
    public static bool CheckUpdateNotification(int notifyCounter, in DateTimeOffset lastNotificationTime, in DateTimeOffset now)
    {
        TimeSpan elapsed = now - lastNotificationTime;

        return notifyCounter switch
        {
            >= 7 when elapsed > TimeSpan.FromHours(5.98) => true,
            >= 3 when elapsed > TimeSpan.FromHours(11.98) => true,
            < 3 when elapsed > TimeSpan.FromHours(23.98) => true,
            _ => false
        };
    }

    public static string GetProgressBar(double number, double elapsed, double duration)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(number);
        ArgumentOutOfRangeException.ThrowIfNegative(elapsed);
        ArgumentOutOfRangeException.ThrowIfNegative(duration);

        // A duration of 0 is unknown, and a song can run past the duration that is known.
        int position = (duration is 0)
            ? 0
            : Convert.ToInt32(double.Min(number, double.Floor(number * (elapsed / duration))));

        StringBuilder bar = new();
        for (int i = 0; i <= number; i++)
        {
            if (i == position)
            {
                bar.Append(":radio_button:");
            }
            else
            {
                bar.Append('▬');
            }
        }

        return bar.ToString();
    }

    [SuppressMessage("Globalization", "CA1308:Normalize strings to uppercase", Justification = "Make it more universal")]
    public static string GetReadableBool(bool value, ReadableBools type, LetterCase letterCase = LetterCase.Capitalised)
    {
        string result = type switch
        {
            ReadableBools.EnabledDisabled => (value) ? "Enabled" : "Disabled",
            ReadableBools.StartedStopped => (value) ? "Started" : "Stopped",
            ReadableBools.YesNo => (value) ? "Yes" : "No",
            _ => throw new ArgumentOutOfRangeException(nameof(type), type, message: null)
        };

        return (letterCase is LetterCase.Lower) ? result.ToLowerInvariant() : result;
    }

    /// <summary>
    /// Keeps the scheme, the host and the port of an address, without a user name and password.
    /// </summary>
    public static Uri SanitizeUri(Uri uri)
    {
        ArgumentNullException.ThrowIfNull(uri);

        return new(uri.GetComponents(UriComponents.SchemeAndServer, UriFormat.UriEscaped));
    }
}
