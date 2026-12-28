using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text;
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

    public static Task<string> CreateTemporaryFileAsync(string content, string? fileName = null)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(content);

        return CreateTemporaryFileCoreAsync(content, fileName);
    }

    private static async Task<string> CreateTemporaryFileCoreAsync(string content, string? fileName)
    {
        string temporaryFilePath = (!string.IsNullOrEmpty(fileName))
            ? Path.Combine(Path.GetTempPath(), Path.GetFileName(fileName))
            : Path.Combine(Path.GetTempPath(), Path.GetRandomFileName());

        await File.WriteAllTextAsync(temporaryFilePath, content);

        return temporaryFilePath;
    }

    public static Task CreateZipFileAsync(string zipFileName, string zipFileDirectory, string filesDirectory)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(zipFileName);
        ArgumentException.ThrowIfNullOrWhiteSpace(zipFileDirectory);
        ArgumentException.ThrowIfNullOrWhiteSpace(filesDirectory);

        return CreateZipFileCoreAsync(zipFileName, zipFileDirectory, filesDirectory);
    }

    private static async Task CreateZipFileCoreAsync(string zipFileName, string zipFileDirectory, string filesDirectory)
    {
        string zipPath = Path.Combine(zipFileDirectory, zipFileName);
        await using FileStream stream = new(zipPath, FileMode.Create);
        await using ZipArchive zipFile = new(stream, ZipArchiveMode.Create, leaveOpen: false, Encoding.UTF8);
        foreach (string file in Directory.EnumerateFiles(filesDirectory))
        {
            string fileName = Path.GetFileName(file);
            await zipFile.CreateEntryFromFileAsync(file, fileName, CompressionLevel.SmallestSize);
        }

        if (!File.Exists(zipPath))
            throw new FileNotFoundException($"The zip file {zipPath} was not created.");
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

    public static Task<string> GetFileContentAsync(string path)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);

        return GetFileContentCoreAsync(path);
    }

    private static async Task<string> GetFileContentCoreAsync(string path)
        => await File.ReadAllTextAsync(path);

    public static IEnumerable<string> GetFilesInDirectory(string path, bool latest = false)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);

        return (!latest)
            ? Directory.EnumerateFiles(path)
            : Directory.EnumerateFiles(path).OrderDescending(StringComparer.Ordinal);
    }

    public static Task WriteToFileAsync(string path, string content)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);
        ArgumentException.ThrowIfNullOrWhiteSpace(content);

        return WriteToFileCoreAsync(path, content);
    }

    private static async Task WriteToFileCoreAsync(string path, string content)
        => await File.WriteAllTextAsync(path, content);
}
