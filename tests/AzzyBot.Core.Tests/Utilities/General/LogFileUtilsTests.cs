using System;
using System.IO;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Core.Utilities.General;

using Xunit;

namespace AzzyBot.Core.Tests.Utilities.General;

public sealed class LogFileUtilsTests
{
    private static async Task WriteAsync(string folder, string name, int minute)
    {
        string path = Path.Join(folder, name);
        await File.WriteAllTextAsync(path, "content", TestContext.Current.CancellationToken);
        File.SetLastWriteTimeUtc(path, new DateTimeOffset(2026, 12, 16, 12, minute, 0, TimeSpan.Zero).UtcDateTime);
    }

    [Fact]
    public async Task OnlyTheLogsAreGivenAndTheLastWrittenOneFirstAsync()
    {
        using TemporaryFolder folder = new();
        await WriteAsync(folder.FullName, "AzzyBot_2026-12-16.log", 1);
        await WriteAsync(folder.FullName, "AzzyBot_2026-12-161.log", 2);
        await WriteAsync(folder.FullName, "notes.log", 3);

        string[] names = [.. LogFileUtils.GetLogFiles(folder.FullName).Select(static file => file.Name)];

        string[] expected = ["AzzyBot_2026-12-161.log", "AzzyBot_2026-12-16.log"];
        Assert.Equal(expected, names);
    }
}
