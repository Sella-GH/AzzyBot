using System;
using System.Collections.Generic;
using System.Text.Json.Nodes;
using System.Threading.Tasks;

using AzzyBot.Bot.IntegrationTests.Discord;

using Xunit;

namespace AzzyBot.Bot.IntegrationTests.Commands.AzuraCast;

public sealed class DjGroupTests(BotFixture bot)
{
    [Fact]
    public async Task AMemberWithoutTheRoleIsRefusedAsync()
    {
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { ["station"] = BotFixture.UploadStationId, ["song"] = "Trial title" };
        SlashCommandCall call = new() { Name = "dj add-internal-song-request", UserId = FakeServer.ListenerId, ChannelId = FakeServer.GeneralChannelId, Options = options };

        JsonObject answer = await bot.RunAsync(call, TestContext.Current.CancellationToken);

        Assert.Equal($"You don't have the required permissions to execute this command!\nPlease contact <@&{FakeServer.ToText(FakeServer.StationAdminRoleId)}>.", $"{answer["content"]}");
    }
}
