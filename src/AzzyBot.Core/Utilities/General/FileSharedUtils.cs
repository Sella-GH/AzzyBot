using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using Dameng.SepEx;

using nietras.SeparatedValues;

namespace AzzyBot.Core.Utilities.General;

public static class FileSharedUtils
{
    public static void CreateCsvFile<T>(IEnumerable<T> content, string path) where T : ISepParsable<T>
    {
        ArgumentNullException.ThrowIfNull(content);
        ArgumentException.ThrowIfNullOrWhiteSpace(path);

        using SepWriter writer = Sep.New(',').Writer(static options => options with
        {
            CultureInfo = CultureInfo.InvariantCulture,
            Escape = true,
            WriteHeader = true
        })
            .ToFile(path);

        writer.WriteRecords(content);
    }

    public static void DeleteFile(string path)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);

        // File.Delete accepts a missing file but not a missing folder.
        if (File.Exists(path))
            File.Delete(path);
    }

    public static void DeleteFiles(IEnumerable<string> paths)
    {
        ArgumentNullException.ThrowIfNull(paths);

        foreach (string path in paths)
        {
            File.Delete(path);
        }
    }

    public static void DeleteFiles(string path, string startingName)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);
        ArgumentException.ThrowIfNullOrWhiteSpace(startingName);

        if (!Directory.Exists(path))
            return;

        foreach (string file in Directory.EnumerateFiles(path, $"{startingName}*"))
        {
            File.Delete(file);
        }
    }

    public static Task<string> GetFileContentAsync(string path, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);

        return GetFileContentCoreAsync(path, cancellationToken);
    }

    private static async Task<string> GetFileContentCoreAsync(string path, CancellationToken cancellationToken)
        => await File.ReadAllTextAsync(path, cancellationToken);

    public static IEnumerable<string> GetFilesInDirectory(string path, bool latest = false)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);

        return (!latest)
            ? Directory.EnumerateFiles(path)
            : Directory.EnumerateFiles(path).OrderDescending(StringComparer.Ordinal);
    }

    public static Task WriteToFileAsync(string path, string content, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);
        ArgumentException.ThrowIfNullOrWhiteSpace(content);

        return WriteToFileCoreAsync(path, content, cancellationToken);
    }

    private static async Task WriteToFileCoreAsync(string path, string content, CancellationToken cancellationToken)
        => await File.WriteAllTextAsync(path, content, cancellationToken);
}
