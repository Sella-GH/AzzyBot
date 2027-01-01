using System;
using System.Collections.Generic;
using System.Text.Json.Nodes;

namespace AzzyBot.Bot.IntegrationTests.Discord;

/// <summary>
/// What a person types into Discord, and where.
/// </summary>
internal sealed record class SlashCommandCall
{
    /// <summary>
    /// Gets the command as Discord shows it, with its groups and without the slash.
    /// </summary>
    public required string Name { get; init; }
    public ulong ServerId { get; init; } = FakeServer.ServerId;
    public required ulong UserId { get; init; }
    public required ulong ChannelId { get; init; }
    public IReadOnlyDictionary<string, JsonNode> Options { get; init; } = new Dictionary<string, JsonNode>(StringComparer.Ordinal);

    /// <summary>
    /// Gets the option in which the person is still typing, or <see langword="null"/> for a command that was sent.
    /// </summary>
    public string? TypedOption { get; init; }

    /// <summary>
    /// Gets the file of the option that takes one.
    /// </summary>
    public FakeAttachment? Attachment { get; init; }
}
