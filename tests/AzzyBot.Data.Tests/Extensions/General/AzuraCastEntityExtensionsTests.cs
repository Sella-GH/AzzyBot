using System;

using AzzyBot.Core.Services.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Extensions.General;

using Microsoft.EntityFrameworkCore;

using Xunit;

namespace AzzyBot.Data.Tests.Extensions.General;

[Collection(nameof(Crypto))]
public sealed class AzuraCastEntityExtensionsTests
{
    [Theory]
    [InlineData("https://RADIO.example.org/public/station", 0)]
    [InlineData("https://other.example.org/", 1)]
    [InlineData("http://radio.example.org/", 1)]
    [InlineData("https://radio.example.org:8443/", 1)]
    public void ANewAddressDeletesTheKeysOfTheStations(string address, int expected)
    {
        using AzzyDbContext context = CreateContext();
        (AzuraCastEntity azuraCast, AzuraCastStationEntity station) = AttachInstance(context);

        int deletedStationKeys = azuraCast.ChangeAddress(new(address), "new key");

        Assert.Equal(expected, deletedStationKeys);
        Assert.Equal(expected is 0, !string.IsNullOrEmpty(station.ApiKey));
        Assert.Equal(address, Crypto.Decrypt(azuraCast.BaseUrl), ignoreCase: true);
    }

    [Fact]
    public void ANewAddressWithoutAKeyChangesNothing()
    {
        using AzzyDbContext context = CreateContext();
        (AzuraCastEntity azuraCast, AzuraCastStationEntity station) = AttachInstance(context);

        Assert.ThrowsAny<ArgumentException>(() => azuraCast.ChangeAddress(new("https://other.example.org/"), apiKey: null));

        Assert.NotEmpty(station.ApiKey);
        Assert.Equal("https://radio.example.org/", Crypto.Decrypt(azuraCast.BaseUrl));
    }

    private static AzzyDbContext CreateContext()
        => new(new DbContextOptionsBuilder<AzzyDbContext>().UseNpgsql().Options);

    /// <summary>
    /// Attaches an instance with one station that has a key of its own and one that has none.
    /// Attaching fills the stations of the instance and needs no database.
    /// </summary>
    private static (AzuraCastEntity AzuraCast, AzuraCastStationEntity Station) AttachInstance(AzzyDbContext context)
    {
        AzuraCastEntity azuraCast = new() { Id = 1, BaseUrl = Crypto.Encrypt("https://radio.example.org/") };
        AzuraCastStationEntity station = new() { Id = 2, AzuraCastId = azuraCast.Id, ApiKey = Crypto.Encrypt("station key") };
        AzuraCastStationEntity stationWithoutKey = new() { Id = 3, AzuraCastId = azuraCast.Id };

        context.Attach(azuraCast);
        context.Attach(station);
        context.Attach(stationWithoutKey);

        return (azuraCast, station);
    }
}
