using System;

using AzzyBot.Core.Enums.General;
using AzzyBot.Core.Utilities.General;

using Xunit;

namespace AzzyBot.Core.Tests.Utilities.General;

public sealed class FormattingSharedUtilsTests
{
    private static readonly DateTimeOffset Now = new(2026, 1, 15, 12, 0, 0, TimeSpan.Zero);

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
        DateTimeOffset lastNotification = Now.AddHours(-hoursSinceTheLast);

        Assert.Equal(expected, FormattingSharedUtils.CheckUpdateNotification(notifyCounter, in lastNotification, in Now));
    }

    [Theory]
    [InlineData(0, 86328, false)]
    [InlineData(0, 86329, true)]
    [InlineData(2, 86328, false)]
    [InlineData(2, 86329, true)]
    [InlineData(3, 43128, false)]
    [InlineData(3, 43129, true)]
    [InlineData(6, 43128, false)]
    [InlineData(6, 43129, true)]
    [InlineData(7, 21528, false)]
    [InlineData(7, 21529, true)]
    public void ANotificationIsDueOnlyPastItsLimit(int notifyCounter, int secondsSinceTheLast, bool expected)
    {
        // Each pair of rows is exactly at a limit of 23.98, 11.98 or 5.98 hours and one second past it.
        DateTimeOffset lastNotification = Now.AddSeconds(-secondsSinceTheLast);

        Assert.Equal(expected, FormattingSharedUtils.CheckUpdateNotification(notifyCounter, in lastNotification, in Now));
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
