using System;

using AzzyBot.Bot.Enums;

using DSharpPlus.Commands.ContextChecks;

namespace AzzyBot.Bot.Commands.Checks;

[AttributeUsage(AttributeTargets.Class | AttributeTargets.Method, Inherited = true, AllowMultiple = false)]
public sealed class AzuraCastFeatureCheckAttribute(AzuraCastFeatures feature) : ContextCheckAttribute
{
    public AzuraCastFeatures Feature { get; } = feature;
}
