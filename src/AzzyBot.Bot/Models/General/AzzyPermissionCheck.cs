using System.Collections.Generic;

using AzzyBot.Data.Entities;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Models.General;

internal sealed record class AzzyPermissionCheck
{
    public DiscordGuild? DiscordGuild { get; init; }
    public IReadOnlyList<ulong>? DiscordGuildIds { get; init; }
    public GuildEntity? GuildEntity { get; init; }
}
