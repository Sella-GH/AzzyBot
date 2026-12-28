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
    public static string CreateCsvFile<T>(IEnumerable<T> content, string? path = null) where T : ISepParsable<T>
    {
        ArgumentNullException.ThrowIfNull(content);

        string filePath = (!string.IsNullOrEmpty(path))
            ? Path.Combine(Path.GetTempPath(), Path.GetFileName(path))
            : Path.Combine(Path.GetTempPath(), Path.GetRandomFileName());

        using SepWriter writer = Sep.New(',').Writer(static options => options with
        {
            CultureInfo = CultureInfo.InvariantCulture,
            Escape = true,
            WriteHeader = true
        })
            .ToFile(filePath);

        writer.WriteRecords(content);

        return filePath;
    }

    public static Task<string> CreateTemporaryFileAsync(string content, string? fileName = null, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(content);

        return CreateTemporaryFileCoreAsync(content, fileName, cancellationToken);
    }

    private static async Task<string> CreateTemporaryFileCoreAsync(string content, string? fileName, CancellationToken cancellationToken)
    {
        string temporaryFilePath = (!string.IsNullOrEmpty(fileName))
            ? Path.Combine(Path.GetTempPath(), Path.GetFileName(fileName))
            : Path.Combine(Path.GetTempPath(), Path.GetRandomFileName());

        await File.WriteAllTextAsync(temporaryFilePath, content, cancellationToken);

        return temporaryFilePath;
    }

    public static void DeleteFile(string path)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);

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
