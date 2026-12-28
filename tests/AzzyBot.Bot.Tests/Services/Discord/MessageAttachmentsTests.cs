using System;
using System.IO;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.Discord;
using AzzyBot.Core.Utilities.General;

using DSharpPlus.Entities;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.Discord;

public sealed class MessageAttachmentsTests : IDisposable
{
    private readonly TemporaryFolder _folder = new();

    public void Dispose()
        => _folder.Dispose();

    private async Task<string> CreateFileAsync(string name, int size)
    {
        string path = Path.Join(_folder.FullName, name);
        await File.WriteAllBytesAsync(path, new byte[size], TestContext.Current.CancellationToken);

        return path;
    }

    [Fact]
    public async Task TheLimitCountsTheFilesTogetherAsync()
    {
        string first = await CreateFileAsync("first.txt", 6);
        string second = await CreateFileAsync("second.txt", 6);
        DiscordMessageBuilder builder = new();

        await using (MessageAttachments attachments = new([first, second]))
        {
            attachments.AttachTo(builder, sizeLimit: 10);

            Assert.Equal("first.txt", Assert.Single(builder.Files.Select(static f => f.FileName)));
        }

        Assert.False(File.Exists(first));
        Assert.False(File.Exists(second));
    }

    [Fact]
    public async Task AFileThatCannotBeOpenedLeavesNoneBehindAsync()
    {
        string first = await CreateFileAsync("first.txt", 6);
        string missing = Path.Join(_folder.FullName, "missing.txt");
        DiscordMessageBuilder builder = new();

        await Assert.ThrowsAsync<FileNotFoundException>(async () =>
        {
            await using MessageAttachments attachments = new([first, missing]);
            attachments.AttachTo(builder, sizeLimit: 100);
        });

        Assert.False(File.Exists(first));
    }
}
