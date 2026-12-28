using System;

using AzzyBot.Bot.Enums.AzuraCast;

using DSharpPlus.Commands.ContextChecks;

namespace AzzyBot.Bot.Checks.AzuraCast;

[AttributeUsage(AttributeTargets.Class | AttributeTargets.Method, Inherited = true, AllowMultiple = false)]
internal sealed class AzuraCastFeatureCheckAttribute(AzuraCastFeatures feature) : ContextCheckAttribute
{
    public AzuraCastFeatures Feature { get; } = feature;
}
