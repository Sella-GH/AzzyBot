using System.Collections.Generic;
using System.Runtime.InteropServices;

using AzzyBot.Data.Entities;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Structs.General;

[StructLayout(LayoutKind.Auto)]
public readonly record struct AzzyPermissionCheck
{
    public DiscordGuild? DiscordGuild { get; init; }
    public IReadOnlyList<ulong>? DiscordGuildIds { get; init; }
    public GuildEntity? GuildEntity { get; init; }
}
