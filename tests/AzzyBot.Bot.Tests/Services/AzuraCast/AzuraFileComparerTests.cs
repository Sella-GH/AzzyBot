using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

public sealed class AzuraFileComparerTests
{
    private readonly AzuraFileComparer _comparer = new();

    private static AzuraFile Create(string uniqueId = "unique", string songId = "song", string title = "Title")
        => new()
        {
            UniqueId = uniqueId,
            SongId = songId,
            Path = "folder/file.mp3",
            Artist = "Artist",
            Title = title
        };

    [Fact]
    public void TwoNullsAreEqual()
        => Assert.True(_comparer.Equals(x: null, y: null));

    [Fact]
    public void AFileAndNullAreNotEqualInEitherOrder()
    {
        AzuraFile file = Create();

        Assert.False(_comparer.Equals(file, y: null));
        Assert.False(_comparer.Equals(x: null, file));
    }

    [Fact]
    public void OnlyTheIdsCountAndTheirCaseDoesNot()
    {
        AzuraFile upper = Create("ABC", "DEF", "One");
        AzuraFile lower = Create("abc", "def", "Two");

        Assert.True(_comparer.Equals(upper, lower));
        Assert.Equal(_comparer.GetHashCode(upper), _comparer.GetHashCode(lower));
    }

    [Theory]
    [InlineData("other", "song")]
    [InlineData("unique", "other")]
    public void ADifferentIdIsNotEqual(string uniqueId, string songId)
        => Assert.False(_comparer.Equals(Create(), Create(uniqueId, songId)));
}
