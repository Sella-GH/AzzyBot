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
    public void TheSameReferenceIsEqual()
    {
        AzuraFile file = Create();

        Assert.True(_comparer.Equals(file, file));
    }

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
    public void IdsThatDifferOnlyInCaseAreEqual()
        => Assert.True(_comparer.Equals(Create("ABC", "DEF"), Create("abc", "def")));

    [Fact]
    public void FilesWithTheSameIdsAreEqualWhateverTheTitle()
        => Assert.True(_comparer.Equals(Create(title: "One"), Create(title: "Two")));

    [Theory]
    [InlineData("other", "song")]
    [InlineData("unique", "other")]
    public void ADifferentIdIsNotEqual(string uniqueId, string songId)
        => Assert.False(_comparer.Equals(Create(), Create(uniqueId, songId)));

    [Fact]
    public void EqualFilesThatDifferInCaseHaveTheSameHash()
        => Assert.Equal(_comparer.GetHashCode(Create("ABC", "DEF")), _comparer.GetHashCode(Create("abc", "def")));

    [Fact]
    public void TheHashOfNullIsZero()
        => Assert.Equal(0, _comparer.GetHashCode(null));

    [Theory]
    [InlineData("other", "song")]
    [InlineData("unique", "other")]
    public void TheHashDependsOnBothIds(string uniqueId, string songId)
        => Assert.NotEqual(_comparer.GetHashCode(Create()), _comparer.GetHashCode(Create(uniqueId, songId)));
}
