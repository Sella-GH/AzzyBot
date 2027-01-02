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

namespace AzzyBot.Core.Utilities;

public static class FileOperations
{
    public static string CreateCsvFile<T>(IEnumerable<T> content, string? path = null) where T : ISepParsable<T>
    {
        ArgumentNullException.ThrowIfNull(content);

        string filePath = (!string.IsNullOrEmpty(path))
            ? Path.Combine(Path.GetTempPath(), Path.GetFileName(path))
            : Path.Combine(Path.GetTempPath(), Path.GetRandomFileName());

        using SepWriter writ = Sep.New(',').Writer(static o => o with
        {
            CultureInfo = CultureInfo.InvariantCulture,
            Escape = true,
            WriteHeader = true
        })
            .ToFile(filePath);

        writ.WriteRecords(content);

        return filePath;
    }

    public static async Task<string> CreateTempFileAsync(string content, string? fileName = null)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(content);

        string tempFilePath = (!string.IsNullOrEmpty(fileName))
            ? Path.Combine(Path.GetTempPath(), Path.GetFileName(fileName))
            : Path.Combine(Path.GetTempPath(), Path.GetRandomFileName());

        await File.WriteAllTextAsync(tempFilePath, content);

        return tempFilePath;
    }

    public static async Task CreateZipFileAsync(string zipFileName, string zipFileDir, string filesDir)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(zipFileName);
        ArgumentException.ThrowIfNullOrWhiteSpace(zipFileDir);
        ArgumentException.ThrowIfNullOrWhiteSpace(filesDir);

        string zipPath = Path.Combine(zipFileDir, zipFileName);
        await using FileStream stream = new(zipPath, FileMode.Create);
        await using ZipArchive zipFile = new(stream, ZipArchiveMode.Create, false, Encoding.UTF8);
        foreach (string file in Directory.EnumerateFiles(filesDir))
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

        // File.Delete accepts a missing file but not a missing folder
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

    public static Task<byte[]> GetBase64BytesFromFileAsync(string path)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);

        return File.ReadAllBytesAsync(path);
    }

    public static Task<string> GetFileContentAsync(string path)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);

        return File.ReadAllTextAsync(path);
    }

    public static IEnumerable<string> GetFilesInDirectory(string path, bool latest = false)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);

        return (!latest) ? Directory.EnumerateFiles(path) : Directory.EnumerateFiles(path).OrderDescending();
    }

    public static async Task WriteToFileAsync(string path, string content)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(path);
        ArgumentException.ThrowIfNullOrWhiteSpace(content);

        await File.WriteAllTextAsync(path, content);
    }
}
