using System;

using AzzyBot.Bot.Enums.AzuraCast;

using DSharpPlus.Commands.ContextChecks;

namespace AzzyBot.Bot.Checks.AzuraCast;

[AttributeUsage(AttributeTargets.Class | AttributeTargets.Method, Inherited = true, AllowMultiple = false)]
#pragma warning disable MA0109 // Consider adding an overload with a Span<T> or Memory<T>
public sealed class AzuraCastDiscordPermissionCheckAttribute(AzuraCastDiscordPermission[] perms) : ContextCheckAttribute
#pragma warning restore MA0109 // Consider adding an overload with a Span<T> or Memory<T>
{
    public AzuraCastDiscordPermission[] Perms { get; private init; } = perms;
}
