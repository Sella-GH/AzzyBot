using System;
using System.Collections.Generic;

using AzzyBot.Bot.Enums.General;

using DSharpPlus.Commands.ContextChecks;

namespace AzzyBot.Bot.Checks.General;

[AttributeUsage(AttributeTargets.Class | AttributeTargets.Method, Inherited = true, AllowMultiple = false)]
#pragma warning disable MA0109 // Consider adding an overload with a Span<T> or Memory<T>
internal sealed class ModuleActivatedCheckAttribute(AzzyModules[] modules) : ContextCheckAttribute
#pragma warning restore MA0109 // Consider adding an overload with a Span<T> or Memory<T>
{
    public IReadOnlyList<AzzyModules> Modules { get; } = modules;
}
