using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

public sealed class AzuraCastPlaylistFileTests
{
    [Theory]
    [InlineData(3, "rock_pop-2", "3-rock_pop-2.m3u")]
    [InlineData(4, """../..\C:radio""", "4-______C_radio.m3u")]
    public void TheNameOfAnExportIsTheIdAndTheSafeCharactersOfTheShortName(int id, string shortName, string expected)
    {
        AzuraPlaylist playlist = new() { Id = id, ShortName = shortName };

        string name = AzuraCastPlaylistFile.BuildName(playlist, "m3u");

        Assert.Equal(expected, name);
    }
}
