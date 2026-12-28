using System.Runtime.InteropServices;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Structs.General;

[StructLayout(LayoutKind.Auto)]
internal readonly record struct AzzyInactiveGuild
{
    public required DiscordGuild Guild { get; init; }
    public required bool HasConfig { get; init; }
    public required bool HasAcceptedLegals { get; init; }
}
