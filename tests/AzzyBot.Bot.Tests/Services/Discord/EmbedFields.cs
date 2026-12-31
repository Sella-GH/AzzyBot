using System;
using System.Linq;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Tests.Services.Discord;

/// <summary>
/// Finds what an embed shows in a field.
/// </summary>
internal static class EmbedFields
{
    public static string? Find(DiscordEmbed embed, string name)
        => embed.Fields?.SingleOrDefault(field => string.Equals(field.Name, name, StringComparison.Ordinal))?.Value;
}
