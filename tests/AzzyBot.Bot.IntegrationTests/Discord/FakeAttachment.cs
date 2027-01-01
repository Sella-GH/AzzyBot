using System;

namespace AzzyBot.Bot.IntegrationTests.Discord;

/// <summary>
/// A file that a person hands over with a command, and that Discord offers for download.
/// </summary>
internal sealed class FakeAttachment(string fileName, byte[] content)
{
    public const string Host = "cdn.discordapp.com";

    public string FileName { get; } = fileName;
    public ReadOnlyMemory<byte> Content { get; } = content;
    public Uri Address { get; } = new($"https://{Host}/attachments/{fileName}");
}
