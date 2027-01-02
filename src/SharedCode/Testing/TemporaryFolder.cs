#nullable enable

using System;
using System.IO;

namespace SharedCode.Testing;

/// <summary>
/// A new folder below the system folder for temporary files, which is deleted at the end.
/// </summary>
// The framework creates such a folder, but does not delete it and does not delete a file that is marked read-only on Windows.
internal sealed class TemporaryFolder(string prefix) : IDisposable
{
    private readonly DirectoryInfo _folder = Directory.CreateTempSubdirectory(prefix);

    public string FullName
        => _folder.FullName;

    public string PathOf(params string[] parts)
        => Path.Join([FullName, .. parts]);

    public void Dispose()
    {
        try
        {
            ClearReadOnlyMarks();
            _folder.Delete(recursive: true);
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
        {
            // A leftover fails no test, and the system empties its folder for temporary files.
        }
    }

    /// <summary>
    /// Leaves links and what lies behind them as they are, because that can be outside of this folder.
    /// </summary>
    private void ClearReadOnlyMarks()
    {
        EnumerationOptions everythingButLinks = new()
        {
            AttributesToSkip = FileAttributes.ReparsePoint,
            IgnoreInaccessible = true,
            RecurseSubdirectories = true
        };

        foreach (FileSystemInfo entry in _folder.EnumerateFileSystemInfos("*", everythingButLinks))
        {
            if (!entry.Attributes.HasFlag(FileAttributes.ReadOnly))
                continue;

            entry.Attributes &= ~FileAttributes.ReadOnly;
        }
    }
}
