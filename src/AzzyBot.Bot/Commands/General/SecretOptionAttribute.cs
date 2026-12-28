using System;

namespace AzzyBot.Bot.Commands.General;

/// <summary>
/// Marks an option of a command whose value no report may name.
/// </summary>
[AttributeUsage(AttributeTargets.Parameter)]
internal sealed class SecretOptionAttribute : Attribute;
