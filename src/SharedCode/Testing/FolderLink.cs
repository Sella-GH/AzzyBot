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
    private static readonly TimeSpan CommandTimeout = TimeSpan.FromSeconds(30);

    /// <summary>
    /// Creates the link, and tells whether that worked.
    /// </summary>
    public static bool TryCreate(string link, string target)
    {
        string fullLink = Path.GetFullPath(link);
        string fullTarget = Path.GetFullPath(target);

        if (OperatingSystem.IsWindows())
            return TryCreateJunction(fullLink, fullTarget);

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

    [SuppressMessage("Design", "MA0045:Do not use blocking calls in a sync method", Justification = "Synchronous tests call it too, and the wait for mklink has a limit (2027-01-02).")]
    private static bool TryCreateJunction(string link, string target)
    {
        ProcessStartInfo startInfo = new(Path.Join(Environment.SystemDirectory, "cmd.exe"), $"/c mklink /J \"{link}\" \"{target}\"")
        {
            CreateNoWindow = true,
            UseShellExecute = false,
            RedirectStandardOutput = true,
            RedirectStandardError = true
        };

        using Process? process = Process.Start(startInfo);
        if (process is null)
            return false;

        if (process.WaitForExit(CommandTimeout))
            return process.ExitCode is 0;

        process.Kill(entireProcessTree: true);

        return false;
    }
}
