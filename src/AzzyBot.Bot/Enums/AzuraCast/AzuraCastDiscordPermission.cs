using System.Diagnostics.CodeAnalysis;

namespace AzzyBot.Bot.Enums.AzuraCast;

[SuppressMessage("Naming", "CA1711:Identifiers should not have incorrect suffix", Justification = "It names what a member may do in Discord, not a permission of the framework.")]
internal enum AzuraCastDiscordPermission
{
    InstanceAdminGroup,
    StationAdminGroup,
    StationDJGroup
}
