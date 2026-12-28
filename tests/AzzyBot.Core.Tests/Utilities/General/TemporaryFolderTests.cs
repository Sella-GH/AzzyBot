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
        using TemporaryFolder folder = new();
        using TemporaryFolder other = new();
        await File.WriteAllTextAsync(Path.Join(folder.FullName, "file.txt"), "content", TestContext.Current.CancellationToken);

        folder.Dispose();

        Assert.NotEqual(folder.FullName, other.FullName, StringComparer.Ordinal);
        Assert.False(Directory.Exists(folder.FullName));
    }
}
