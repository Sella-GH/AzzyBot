using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

using SharedCode.Logging;

namespace AzzyBot.Core.Utilities.General;

/// <summary>
/// The log files of the bot.
/// </summary>
public static class LogFileUtils
{
    /// <summary>
    /// The start of the name of each log file, before the date.
    /// </summary>
    public const string Prefix = "AzzyBot_";

    /// <summary>
    /// Gives the log files in a folder, the one that was written last first, and no other file.
    /// </summary>
    // A day goes on in further files once one is full, and their names do not sort in the order in which they are written.
    public static IEnumerable<FileInfo> GetLogFiles(string folder)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(folder);

        return new DirectoryInfo(folder)
            .EnumerateFiles()
            .Where(static file => DailyLogFileUtils.IsDailyLog(file.Name, Prefix))
            .OrderByDescending(static file => new DateTimeOffset(file.LastWriteTimeUtc));
    }
}
