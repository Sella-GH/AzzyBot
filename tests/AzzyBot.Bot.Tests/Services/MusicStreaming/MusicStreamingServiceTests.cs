using System;

using AzzyBot.Bot.Services.MusicStreaming;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.MusicStreaming;

public sealed class MusicStreamingServiceTests
{
    [Theory]
    [InlineData("https://example.com/listen/rock/radio.mp3", true)]
    [InlineData("https://example.com/listen/rock2/radio.mp3", false)]
    public void AStreamBelongsOnlyToTheStationThatItsPathNames(string playedAddress, bool expected)
    {
        Uri station = new("https://example.com/listen/rock");

        bool isOfStation = MusicStreamingService.IsStreamOfStation(new(playedAddress), station);

        Assert.Equal(expected, isOfStation);
    }
}
