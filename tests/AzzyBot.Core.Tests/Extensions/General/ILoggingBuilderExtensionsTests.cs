using System;
using System.IO;
using System.Threading.Tasks;

using AzzyBot.Core.Extensions.General;
using AzzyBot.Core.Utilities.General;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Time.Testing;

using Xunit;

namespace AzzyBot.Core.Tests.Extensions.General;

public sealed class ILoggingBuilderExtensionsTests
{
    [Fact]
    public async Task AnEntryStandsOnOneLineOfTheFileOfItsDayAsync()
    {
        using TemporaryFolder folder = new();
        FakeTimeProvider stubTime = new(new(2026, 12, 16, 12, 0, 0, TimeSpan.Zero));

        // Disposing the factory writes the queued entries and closes the file.
        using (ILoggerFactory factory = LoggerFactory.Create(builder => builder.AzzyBotLogging(folder.FullName, LogLevel.Information, stubTime)))
        {
            ILogger logger = factory.CreateLogger("Sample");
            logger.Log(LogLevel.Information, new EventId(7), "first\nsecond", exception: null, static (state, _) => state);
        }

        string content = await File.ReadAllTextAsync(Path.Join(folder.FullName, "Logs", "AzzyBot_2026-12-16.log"), TestContext.Current.CancellationToken);
        Assert.Equal($"[2026-12-16T12:00:00+00:00] Information: Sample[7] first second{Environment.NewLine}", content);
    }
}
