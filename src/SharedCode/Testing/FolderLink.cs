#nullable enable

using System;
using System.Diagnostics;
using System.Diagnostics.CodeAnalysis;
using System.IO;

namespace SharedCode.Testing;

/// <summary>
/// Creates a link to a folder that needs no extra right: a junction on Windows and a symbolic link elsewhere.
/// </summary>
// The framework creates only symbolic links, which Windows refuses without a right of their own.
internal static class FolderLink
{
    /// <summary>
    /// Creates the link, and tells whether that worked.
    /// </summary>
    [SuppressMessage("Design", "MA0045:Do not use blocking calls in a sync method", Justification = "Synchronous tests call it too, and mklink ends at once (2027-01-02).")]
    public static bool TryCreate(string link, string target)
    {
        string fullLink = Path.GetFullPath(link);
        string fullTarget = Path.GetFullPath(target);

        if (OperatingSystem.IsWindows())
        {
            ProcessStartInfo startInfo = new(Path.Join(Environment.SystemDirectory, "cmd.exe"), $"/c mklink /J \"{fullLink}\" \"{fullTarget}\"")
            {
                CreateNoWindow = true,
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true
            };
            using Process? process = Process.Start(startInfo);
            process?.WaitForExit();

            return process?.ExitCode is 0;
        }

        try
        {
            Directory.CreateSymbolicLink(fullLink, fullTarget);

            return true;
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
        {
            return false;
        }
    }
}
