#nullable enable

using System;
using System.IO;

namespace SharedCode.Testing;

/// <summary>
/// The folder of the repository whose build output is running.
/// </summary>
internal static class RepositoryFolder
{
    /// <summary>
    /// The first folder upwards from the program that holds a solution file.
    /// </summary>
    public static string Root { get; } = FindRoot();

    private static string FindRoot()
    {
        for (DirectoryInfo? folder = new(AppContext.BaseDirectory); folder is not null; folder = folder.Parent)
        {
            if (folder.GetFiles("*.slnx").Length is not 0)
                return folder.FullName;
        }

        throw new InvalidOperationException($"No folder above {AppContext.BaseDirectory} holds a solution file.");
    }
}
