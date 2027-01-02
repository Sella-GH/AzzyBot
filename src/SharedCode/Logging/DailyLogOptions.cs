#nullable enable

using System;

using NReco.Logging.File;

namespace SharedCode.Logging;

/// <summary>
/// How the daily log file is written.
/// </summary>
internal sealed class DailyLogOptions
{
    /// <summary>
    /// The folder of the log files, which is created when it is missing.
    /// </summary>
    public required string Folder { get; init; }

    /// <summary>
    /// The start of each file name, before the date.
    /// </summary>
    public required string Prefix { get; init; }

    /// <summary>
    /// The age in days from which a daily log is deleted at the start, or 0 to keep all of them.
    /// </summary>
    public int CleanUpDays { get; init; }

    /// <summary>
    /// The clock of the file names, the times of the entries and the age of old files.
    /// </summary>
    public TimeProvider TimeProvider { get; init; } = TimeProvider.System;

    /// <summary>
    /// The size at which a file goes on in a further one of the same day, or 0 for no limit.
    /// </summary>
    public long FileSizeLimitBytes { get; init; }

    /// <summary>
    /// The number of files of one day, after which the oldest makes room, or 0 for no limit. It counts only with a size limit.
    /// </summary>
    public int MaxRollingFiles { get; init; }

    /// <summary>
    /// Whether messages and exceptions are cleaned, so that a text from outside cannot add an entry of its own.
    /// </summary>
    public bool CleanText { get; init; }

    /// <summary>
    /// Writes the first line of an entry from the message and the local time, in place of the usual line.
    /// </summary>
    public Func<LogMessage, DateTimeOffset, string>? FormatFirstLine { get; init; }
}
