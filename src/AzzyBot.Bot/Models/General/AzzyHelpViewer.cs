using DSharpPlus.Entities;

namespace AzzyBot.Bot.Models.General;

/// <summary>
/// Who asks for help, which decides the commands that the help names.
/// </summary>
internal sealed record class AzzyHelpViewer
{
    public required bool IsAdminServer { get; init; }
    public required bool IsApprovedDebug { get; init; }
    public required DiscordMember Member { get; init; }
}
