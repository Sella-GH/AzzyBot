using System.Diagnostics.CodeAnalysis;
using System.Runtime.InteropServices;

namespace AzzyBot.Bot.Structs.Discord;

[SuppressMessage("Design", "CA1056:URI-like properties should not be strings", Justification = "Not relevant here.")]
[StructLayout(LayoutKind.Auto)]
internal readonly record struct EmbedAuthor
{
    public string? Name { get; init; }
    public string? Url { get; init; }
    public string? IconUrl { get; init; }
}
