using System.IO;

using AzzyBot.Core.Utilities.General;

using Xunit;

namespace AzzyBot.Core.Tests.Utilities.General;

public sealed class FileSharedUtilsTests
{
    [Fact]
    public void AMissingFolderHoldsNothingToDelete()
    {
        using TemporaryFolder folder = new();
        string missingFolder = Path.Join(folder.FullName, "missing");

        Assert.Null(Record.Exception(() => FileSharedUtils.DeleteFile(Path.Join(missingFolder, "1-files.json"))));
        Assert.Null(Record.Exception(() => FileSharedUtils.DeleteFiles(missingFolder, "1-")));
    }
}
