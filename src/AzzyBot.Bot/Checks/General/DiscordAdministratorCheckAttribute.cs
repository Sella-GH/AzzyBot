using System;

using DSharpPlus.Commands.ContextChecks;

namespace AzzyBot.Bot.Checks.General;

[AttributeUsage(AttributeTargets.Class | AttributeTargets.Method, Inherited = true, AllowMultiple = false)]
internal sealed class DiscordAdministratorCheckAttribute : ContextCheckAttribute
{
    /// <summary>
    /// Says whether the check defers the answer, which a command that chooses its own first answer switches off.
    /// </summary>
    public bool DefersAnswer { get; init; } = true;
}
