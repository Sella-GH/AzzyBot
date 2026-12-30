using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

public sealed class AzuraCastPlaylistFileTests
{
    [Fact]
    public void TheNameOfAnExportIsTheIdAndTheSafeCharactersOfTheShortName()
    {
        AzuraPlaylist playlist = new() { Id = 4, ShortName = """../..\C:radio-2""" };

        string name = AzuraCastPlaylistFile.BuildName(playlist, "m3u");

        Assert.Equal("4-______C_radio-2.m3u", name);
    }
}
