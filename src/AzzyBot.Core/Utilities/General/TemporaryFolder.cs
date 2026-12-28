using System;
using System.IO;

namespace AzzyBot.Core.Utilities.General;

/// <summary>
/// A folder of its own for temporary files, with a name that nobody can predict.
/// Disposing it deletes it with everything in it, so close the files before.
/// </summary>
public sealed class TemporaryFolder : IDisposable
{
    public string FullName { get; } = Directory.CreateTempSubdirectory("azzybot-").FullName;

    public void Dispose()
    {
        if (Directory.Exists(FullName))
            Directory.Delete(FullName, recursive: true);
    }
}
