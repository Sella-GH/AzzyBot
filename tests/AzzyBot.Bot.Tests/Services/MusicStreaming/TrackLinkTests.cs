using System;

using AzzyBot.Bot.Services.MusicStreaming;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.MusicStreaming;

public sealed class TrackLinkTests
{
    [Theory]
    [InlineData("https://radio.example.com:8000/listen/a.mp3?token=1", "https://radio.example.com:8000/listen/a.mp3?token=1")]
    [InlineData("icy://radio.example.com/a", "http://radio.example.com/a")]
    [InlineData("  HTTP://radio.example.com/a", "http://radio.example.com/a")]
    [InlineData("http://2130706433/", "http://127.0.0.1/")]
    [InlineData("http://user@müller.example:8000/a", "http://user@xn--mller-kva.example:8000/a")]
    public void ALinkIsReadInOneForm(string track, string expected)
    {
        bool isRead = TrackLink.TryRead(track, out Uri? link);

        Assert.True(isRead);
        Assert.Equal(expected, link?.AbsoluteUri);
    }

    [Theory]
    [InlineData("http://radio.example.com:port/")]
    [InlineData("http://a\u200Db.example/")]
    public void ALinkWithoutAReadableAddressStaysALink(string track)
    {
        Assert.True(TrackLink.IsLink(track));
        Assert.False(TrackLink.TryRead(track, out _));
    }

    [Fact]
    public void ASearchIsNoLink()
        => Assert.False(TrackLink.IsLink("scsearch:https and http"));
}
