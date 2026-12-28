using System;

using AzzyBot.Core.Enums.General;
using AzzyBot.Core.Utilities.General;

using Xunit;

namespace AzzyBot.Core.Tests.Utilities.General;

public sealed class FormattingSharedUtilsTests
{
    [Theory]
    [InlineData(2, 25, true)]
    [InlineData(2, 23, false)]
    [InlineData(3, 13, true)]
    [InlineData(3, 11, false)]
    [InlineData(6, 7, false)]
    [InlineData(7, 7, true)]
    [InlineData(7, 5, false)]
    public void ANotificationIsDueSoonerTheMoreOftenItWasSent(int notifyCounter, int hoursSinceTheLast, bool expected)
    {
        // The method reads the clock of the system, so every age here lies well away from a limit.
        DateTimeOffset lastNotification = TimeProvider.System.GetUtcNow().AddHours(-hoursSinceTheLast);

        Assert.Equal(expected, FormattingSharedUtils.CheckUpdateNotification(notifyCounter, in lastNotification));
    }

    [Theory]
    [InlineData(1, "▬:radio_button:▬▬▬")]
    [InlineData(4, "▬▬▬▬:radio_button:")]
    public void TheProgressBarMarksTheElapsedShare(int elapsed, string expected)
        => Assert.Equal(expected, FormattingSharedUtils.GetProgressBar(4, elapsed, 4));

    [Theory]
    [InlineData(-1, 1, 1)]
    [InlineData(1, -1, 1)]
    [InlineData(1, 1, -1)]
    public void TheProgressBarRefusesANegativeArgument(double number, double elapsed, double duration)
        => Assert.Throws<ArgumentOutOfRangeException>(() => FormattingSharedUtils.GetProgressBar(number, elapsed, duration));

    [Theory]
    [InlineData(true, ReadableBools.EnabledDisabled, "Enabled")]
    [InlineData(false, ReadableBools.EnabledDisabled, "Disabled")]
    [InlineData(true, ReadableBools.StartedStopped, "Started")]
    [InlineData(false, ReadableBools.StartedStopped, "Stopped")]
    [InlineData(true, ReadableBools.YesNo, "Yes")]
    [InlineData(false, ReadableBools.YesNo, "No")]
    public void ABooleanReadsAsTheChosenPairOfWords(bool value, ReadableBools type, string expected)
        => Assert.Equal(expected, FormattingSharedUtils.GetReadableBool(value, type));

    [Fact]
    public void ABooleanReadsInLowerCaseWhenAsked()
        => Assert.Equal("enabled", FormattingSharedUtils.GetReadableBool(value: true, ReadableBools.EnabledDisabled, lower: true));

    [Fact]
    public void ASanitisedAddressKeepsOnlySchemeHostAndPort()
        => Assert.Equal("http://example.com:8080/", FormattingSharedUtils.SanitizeUri(new("http://example.com:8080/public/station?autoplay=true#top")).AbsoluteUri);
}
