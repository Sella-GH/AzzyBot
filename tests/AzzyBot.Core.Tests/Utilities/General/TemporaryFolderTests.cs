using System;
using System.IO;
using System.Threading.Tasks;

using AzzyBot.Core.Utilities.General;

using Xunit;

namespace AzzyBot.Core.Tests.Utilities.General;

public sealed class TemporaryFolderTests
{
    [Fact]
    public async Task DisposingDeletesTheFolderWithItsFilesAsync()
    {
        using TemporaryFolder other = new();
        string path;
        using (TemporaryFolder folder = new())
        {
            path = folder.FullName;
            await File.WriteAllTextAsync(Path.Join(path, "file.txt"), "content", TestContext.Current.CancellationToken);
        }

        Assert.NotEqual(path, other.FullName, StringComparer.Ordinal);
        Assert.False(Directory.Exists(path));
    }
}
