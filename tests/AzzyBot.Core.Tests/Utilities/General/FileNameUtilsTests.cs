using AzzyBot.Core.Utilities.General;

using Xunit;

namespace AzzyBot.Core.Tests.Utilities.General;

public sealed class FileNameUtilsTests
{
    [Theory]
    [InlineData("a/b.mp3", "b.mp3")]
    [InlineData("""..\b.mp3""", "b.mp3")]
    [InlineData("What's Up?: a<b>.mp3", "What's Up?: a<b>.mp3")]
    [InlineData("a\u200Cb\u200Dc \U0001F600.mp3", "a\u200Cb\u200Dc \U0001F600.mp3")]
    [InlineData("a\nb.mp3", "ab.mp3")]
    [InlineData("a\u200Bb.mp3", "ab.mp3")]
    [InlineData("a\uE000b.mp3", "ab.mp3")]
    [InlineData("a\u0378b.mp3", "ab.mp3")]
    public void AFileNameKeepsItsLastPartWithoutInvisibleCharacters(string name, string expected)
    {
        Assert.True(FileNameUtils.TryGetSafeFileName(name, out string? safeName));
        Assert.Equal(expected, safeName);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("a/   ")]
    [InlineData("""a\.""")]
    [InlineData("..\u200B")]
    public void ANameWithoutAFileIsRefused(string? name)
        => Assert.False(FileNameUtils.TryGetSafeFileName(name, out _));
}
