using AzzyBot.Core.Models.General;
using AzzyBot.Core.Utilities.General;

using Xunit;

namespace AzzyBot.Core.Tests.Utilities.General;

public sealed class HardwareSharedUtilsTests
{
    [Fact]
    public void MemoryThatTheSystemCanReleaseDoesNotCountAsUsed()
    {
        // 16 GiB in total, of which 1 GiB is free and 12 GiB are available.
        string[] memoryInfoLines =
        [
            "MemTotal:       16777216 kB",
            "MemFree:         1048576 kB",
            "MemAvailable:   12582912 kB"
        ];

        AppMemoryUsage memory = HardwareSharedUtils.ParseMemoryUsage(memoryInfoLines);

        AppMemoryUsage expected = new(total: 16, used: 4);
        Assert.Equal(expected, memory);
    }
}
