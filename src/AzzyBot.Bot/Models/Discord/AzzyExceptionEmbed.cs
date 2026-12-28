using System;
using System.Collections.Generic;

namespace AzzyBot.Bot.Models.Discord;

internal sealed record class AzzyExceptionEmbed
{
    public required Exception Exception { get; init; }
    public required string Timestamp { get; init; }
    public string? JsonMessage { get; init; }
    public string? Guild { get; init; }
    public string? Message { get; init; }
    public string? UserMention { get; init; }
    public string? CommandName { get; init; }
    public IReadOnlyDictionary<string, string>? CommandOptions { get; init; }
}
