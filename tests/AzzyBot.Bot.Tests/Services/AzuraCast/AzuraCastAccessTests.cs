using System;

using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Core.Services.General;
using AzzyBot.Data.Entities;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

[Collection(nameof(Crypto))]
public sealed class AzuraCastAccessTests
{
    private const string Address = "https://radio.example.com/";

    private static AzuraCastEntity CreateInstance()
        => new() { BaseUrl = Crypto.Encrypt(Address), AdminApiKey = Crypto.Encrypt("admin-key") };

    [Fact]
    public void TheInstanceIsReachedWithTheAdministratorKey()
    {
        AzuraCastEntity azuraCast = CreateInstance();

        AzuraCastAccess access = AzuraCastAccess.ForInstance(azuraCast);

        Uri expected = new(Address);
        Assert.Equal(expected, access.BaseUrl);
        Assert.Equal("admin-key", access.ApiKey);
    }

    [Fact]
    public void AStationWithItsOwnKeyIsReachedWithThatKey()
    {
        AzuraCastEntity azuraCast = CreateInstance();
        AzuraCastStationEntity station = new() { ApiKey = Crypto.Encrypt("station-key") };

        AzuraCastAccess access = AzuraCastAccess.ForStation(azuraCast, station);

        Uri expected = new(Address);
        Assert.Equal(expected, access.BaseUrl);
        Assert.Equal("station-key", access.ApiKey);
    }

    [Fact]
    public void AStationWithoutItsOwnKeyIsReachedWithTheAdministratorKey()
    {
        AzuraCastEntity azuraCast = CreateInstance();
        AzuraCastStationEntity station = new();

        AzuraCastAccess access = AzuraCastAccess.ForStation(azuraCast, station);

        Assert.Equal("admin-key", access.ApiKey);
    }

    [Fact]
    public void TheTextOfTheAccessShowsNeitherTheAddressNorTheKey()
    {
        AzuraCastAccess access = AzuraCastAccess.ForInstance(CreateInstance());

        Assert.Equal("AzuraCastAccess { }", access.ToString());
    }
}
