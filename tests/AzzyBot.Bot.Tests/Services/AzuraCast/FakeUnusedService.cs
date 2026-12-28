using System;
using System.Reflection;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

/// <summary>
/// Stands in for a service that a test must not reach. Every call fails the test.
/// </summary>
public class FakeUnusedService : DispatchProxy
{
    protected override object? Invoke(MethodInfo? targetMethod, object?[]? args)
        => throw new NotSupportedException(targetMethod?.Name);
}
