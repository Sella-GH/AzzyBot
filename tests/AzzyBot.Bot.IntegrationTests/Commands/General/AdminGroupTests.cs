using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.IntegrationTests.Discord;
using AzzyBot.Core.Constants;

using Xunit;

namespace AzzyBot.Bot.IntegrationTests.Commands.General;

public sealed class AdminGroupTests(BotFixture bot)
{
    private static SlashCommandCall CreateCall(string logFile)
        => new()
        {
            Name = "admin view-logs",
            UserId = FakeServer.OwnerId,
            ChannelId = FakeServer.GeneralChannelId,
            Options = new Dictionary<string, JsonNode>(StringComparer.Ordinal) { ["logfile"] = logFile }
        };

    private static async Task<string> WriteLogAsync(string name, string content, CancellationToken cancellationToken)
    {
        string path = Path.Join(AppContext.BaseDirectory, "Logs", name);
        await File.WriteAllTextAsync(path, content, cancellationToken);

        return path;
    }

    [Fact]
    public async Task ALogIsSentAndKeptAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        string path = await WriteLogAsync("AzzyBot_2026-01-02.log", "A line", token);

        FakeInteraction interaction = await bot.SendAsync(CreateCall(Path.GetFileName(path)), token);
        await interaction.WaitForAnswerAsync(token);

        Assert.Equal("A line", Encoding.UTF8.GetString(Assert.Contains("2026-01-02.log", interaction.Files)));
        Assert.True(File.Exists(path));
    }

    [Fact]
    public async Task ALogOverTheLimitOfDiscordIsNotSentAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        string path = await WriteLogAsync("AzzyBot_2026-01-03.log", new string('x', FileSizeConstants.DiscordFileSize + 1), token);

        FakeInteraction interaction = await bot.SendAsync(CreateCall(Path.GetFileName(path)), token);
        JsonObject answer = await interaction.WaitForAnswerAsync(token);

        Assert.Equal("This file is too big for Discord, so I can't send it.", $"{answer["content"]}");
        Assert.Empty(interaction.Files);
    }
}
