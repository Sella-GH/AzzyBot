using System;

using DSharpPlus.Commands.ContextChecks;

namespace AzzyBot.Bot.Checks.General;

[AttributeUsage(AttributeTargets.Class | AttributeTargets.Method, Inherited = true, AllowMultiple = false)]
internal sealed class DiscordAdministratorCheckAttribute : ContextCheckAttribute;
