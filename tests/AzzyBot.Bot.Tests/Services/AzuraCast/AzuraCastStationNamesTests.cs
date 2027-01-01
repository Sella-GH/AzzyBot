using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Core.Services.General;
using AzzyBot.Data;
using AzzyBot.Data.Entities;

using Microsoft.EntityFrameworkCore;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

[Collection(nameof(Crypto))]
public sealed class AzuraCastStationNamesTests
{
    private readonly IAzuraCastApiService _mockApi = DispatchProxy.Create<IAzuraCastApiService, FakeCalls>();
    private readonly ICronJobManager _mockJobs = DispatchProxy.Create<ICronJobManager, FakeCalls>();
    private readonly IDiscordBotService _mockBot = DispatchProxy.Create<IDiscordBotService, FakeCalls>();

    private static FakeCalls Fake<T>(T proxy)
        => Assert.IsType<FakeCalls>(proxy, exactMatch: false);

    /// <summary>
    /// Reads the names of the stations 7 and 8, whose database ids are 1 and 2.
    /// </summary>
    private async Task<IReadOnlyDictionary<int, string>> ReadAsync(bool isOnline)
    {
        AzuraCastPreferencesEntity preferences = new() { Id = 1, NotificationChannelId = 5 };
        AzuraCastEntity azuraCast = new() { Id = 1, IsOnline = isOnline, BaseUrl = Crypto.Encrypt("https://example.com/"), AdminApiKey = Crypto.Encrypt("key"), Preferences = preferences };

        // Entity Framework Core puts the stations into the collection of their instance, as a read does.
        await using AzzyDbContext database = new(new DbContextOptionsBuilder<AzzyDbContext>().UseNpgsql().Options);
        AzuraCastStationEntity first = new() { Id = 1, StationId = 7, AzuraCast = azuraCast };
        AzuraCastStationEntity second = new() { Id = 2, StationId = 8, AzuraCast = azuraCast };
        database.Attach(first);
        database.Attach(second);
        Fake(_mockJobs).Answer(nameof(ICronJobManager.RunAzuraStatusPingJob), static _ => null);
        Fake(_mockApi).Answer($"get_{nameof(IAzuraCastApiService.AzuraCastPermissionsGuide)}", static _ => "guide");

        return await AzuraCastStationNames.ReadAsync(azuraCast, _mockApi, _mockJobs, _mockBot, TestContext.Current.CancellationToken);
    }

    /// <summary>
    /// Answers the request for station 7 as the test says, and names every other one.
    /// </summary>
    private void AnswerStations(Task<AzuraStation?> answerForSeven)
    {
        async Task<AzuraStation?> AnswerAsync(object?[] args)
            => (args.Contains(7)) ? await answerForSeven : NamedStation();

        Fake(_mockApi).Answer(nameof(IAzuraCastApiService.GetStationAsync), AnswerAsync);
    }

    private static AzuraStation NamedStation()
        => new() { Id = 8, Name = "Radio", Shortcode = "radio", IsPublic = true, Mounts = [], HlsEnabled = false, HlsIsDefault = false };

    [Fact]
    public async Task TheStationsOfAnOfflineInstanceHaveTheirNumbersAndNothingIsAskedAsync()
    {
        IReadOnlyDictionary<int, string> names = await ReadAsync(isOnline: false);

        Assert.Equal("Station 7", names[1]);
        Assert.Equal("Station 8", names[2]);
        Assert.DoesNotContain(nameof(IAzuraCastApiService.GetStationAsync), Fake(_mockApi).Calls, StringComparer.Ordinal);
        Assert.Empty(Fake(_mockJobs).Calls);
    }

    [Fact]
    public async Task AFailedRequestToOneStationLeavesTheOthersTheirNamesAsync()
    {
        HttpRequestException failure = new("The server failed.", inner: null, HttpStatusCode.InternalServerError);
        AnswerStations(Task.FromException<AzuraStation?>(failure));

        IReadOnlyDictionary<int, string> names = await ReadAsync(isOnline: true);

        Assert.Equal("Station 7", names[1]);
        Assert.Equal("Radio", names[2]);
        Assert.Equal([nameof(ICronJobManager.RunAzuraStatusPingJob)], Fake(_mockJobs).Calls);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task AStationThatIsMissingOrRefusesTheKeyIsReportedAndLeavesTheOthersTheirNamesAsync(bool isMissing)
    {
        Fake(_mockBot).Answer(nameof(IDiscordBotService.SendMessageAsync), static _ => Task.FromResult(true));
        Task<AzuraStation?> answer = (isMissing)
            ? Task.FromException<AzuraStation?>(new AzuraCastRequestException())
            : Task.FromResult<AzuraStation?>(null);

        AnswerStations(answer);

        IReadOnlyDictionary<int, string> names = await ReadAsync(isOnline: true);

        Assert.Equal("Station 7", names[1]);
        Assert.Equal("Radio", names[2]);
        Assert.Equal([nameof(IDiscordBotService.SendMessageAsync)], Fake(_mockBot).Calls);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task AnInstanceThatDoesNotAnswerIsAskedOnlyOnceAsync(bool isTimeout)
    {
        Exception failure = (isTimeout)
            ? new TaskCanceledException()
            : new HttpRequestException("The connection failed.");

        AnswerStations(Task.FromException<AzuraStation?>(failure));

        IReadOnlyDictionary<int, string> names = await ReadAsync(isOnline: true);

        Assert.Equal(["Station 7", "Station 8"], names.Values, StringComparer.Ordinal);
        Assert.Single(Fake(_mockApi).Calls, static c => string.Equals(c, nameof(IAzuraCastApiService.GetStationAsync), StringComparison.Ordinal));
        Assert.Equal([nameof(ICronJobManager.RunAzuraStatusPingJob)], Fake(_mockJobs).Calls);
    }
}
