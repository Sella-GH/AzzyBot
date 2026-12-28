using System;

using DSharpPlus.Commands.ContextChecks;

namespace AzzyBot.Bot.Checks.AzuraCast;

[AttributeUsage(AttributeTargets.Class | AttributeTargets.Method, Inherited = true, AllowMultiple = false)]
public sealed class StationRoleOrAdministratorCheckAttribute : ContextCheckAttribute;
