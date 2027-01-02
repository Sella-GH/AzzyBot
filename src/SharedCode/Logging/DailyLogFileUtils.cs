#nullable enable

using System;
using System.Globalization;
using System.IO;

namespace SharedCode.Logging;

/// <summary>
/// Names the daily log files and deletes old ones, and never follows a link.
/// </summary>
// It needs nothing beyond the framework, so that a program with another way to write its log can take this file alone.
internal static class DailyLogFileUtils
{
    private const string DateFormat = "yyyy-MM-dd";
    private const string Extension = ".log";

    private static readonly EnumerationOptions FilesButNoLinks = new()
    {
        AttributesToSkip = FileAttributes.ReparsePoint,
        IgnoreInaccessible = true
    };

    /// <summary>
    /// The name of the log file of today in local time: the prefix, the date and ".log".
    /// </summary>
    public static string GetFileName(string prefix, TimeProvider timeProvider)
    {
        ArgumentNullException.ThrowIfNull(prefix);
        ArgumentNullException.ThrowIfNull(timeProvider);

        return string.Concat(prefix, timeProvider.GetLocalNow().ToString(DateFormat, CultureInfo.InvariantCulture), Extension);
    }

    /// <summary>
    /// Whether a file name is that of a daily log with this prefix, also of a further file of the same day.
    /// </summary>
    public static bool IsDailyLog(string fileName, string prefix)
    {
        ArgumentNullException.ThrowIfNull(fileName);
        ArgumentNullException.ThrowIfNull(prefix);

        if ((fileName.Length < prefix.Length + DateFormat.Length + Extension.Length)
            || !fileName.StartsWith(prefix, StringComparison.Ordinal)
            || !fileName.EndsWith(Extension, StringComparison.Ordinal))
        {
            return false;
        }

        ReadOnlySpan<char> rest = fileName.AsSpan(prefix.Length, fileName.Length - prefix.Length - Extension.Length);

        // A file that reached its size limit goes on in one with a number after the date.
        return DateOnly.TryParseExact(rest[..DateFormat.Length], DateFormat, CultureInfo.InvariantCulture, DateTimeStyles.None, out _)
            && !rest[DateFormat.Length..].ContainsAnyExceptInRange('0', '9');
    }

    /// <summary>
    /// Deletes the daily logs directly in a folder whose last write is more than the given days ago. A failure is no error.
    /// </summary>
    /// <returns>The number of deleted files.</returns>
    // A link as the folder or as a file is left alone, because it would send the delete to another place.
    public static int DeleteOldFiles(string folder, string prefix, int days, TimeProvider timeProvider)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(folder);
        ArgumentNullException.ThrowIfNull(prefix);
        ArgumentNullException.ThrowIfNull(timeProvider);

        // The system follows a link whose path ends in a separator, so the check below has to see the path without it.
        DirectoryInfo directory = new(Path.TrimEndingDirectorySeparator(folder));
        int deleted = 0;
        try
        {
            if (!directory.Exists || directory.Attributes.HasFlag(FileAttributes.ReparsePoint))
                return 0;

            DateTimeOffset limit = timeProvider.GetUtcNow().AddDays(-days);
            foreach (FileInfo file in directory.EnumerateFiles("*", FilesButNoLinks))
            {
                if (IsDailyLog(file.Name, prefix) && (new DateTimeOffset(file.LastWriteTimeUtc) < limit) && TryDelete(file))
                    deleted++;
            }
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
        {
            // Cleaning up must not stop the program. The next start tries again.
        }

        return deleted;
    }

    private static bool TryDelete(FileInfo file)
    {
        try
        {
            file.Delete();

            return true;
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
        {
            // Held open by another process or not ours to delete. The other old files are still deleted.
            return false;
        }
    }
}
