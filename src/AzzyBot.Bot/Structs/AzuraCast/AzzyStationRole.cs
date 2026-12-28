using System.Runtime.InteropServices;

namespace AzzyBot.Bot.Structs.AzuraCast;

[StructLayout(LayoutKind.Auto)]
internal readonly record struct AzzyStationRole
{
    public required ulong Id { get; init; }
    public required string Name { get; init; }
}
