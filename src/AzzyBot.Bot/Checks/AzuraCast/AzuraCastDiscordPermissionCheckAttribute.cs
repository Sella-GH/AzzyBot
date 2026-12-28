using System;
using System.Collections.Generic;

using AzzyBot.Bot.Enums.AzuraCast;

using DSharpPlus.Commands.ContextChecks;

namespace AzzyBot.Bot.Checks.AzuraCast;

[AttributeUsage(AttributeTargets.Class | AttributeTargets.Method, Inherited = true, AllowMultiple = false)]
#pragma warning disable MA0109 // Consider adding an overload with a Span<T> or Memory<T>
internal sealed class AzuraCastDiscordPermissionCheckAttribute(AzuraCastDiscordPermission[] permissions) : ContextCheckAttribute
#pragma warning restore MA0109 // Consider adding an overload with a Span<T> or Memory<T>
{
    public IReadOnlyList<AzuraCastDiscordPermission> Permissions { get; private init; } = permissions;
}
