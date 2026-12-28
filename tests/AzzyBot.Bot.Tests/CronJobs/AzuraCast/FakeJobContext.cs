using System;
using System.Reflection;

namespace AzzyBot.Bot.Tests.CronJobs.AzuraCast;

/// <summary>
/// The context of a job that only hands out its parameter.
/// </summary>
public class FakeJobContext : DispatchProxy
{
    public object? Parameter { get; set; }

    protected override object? Invoke(MethodInfo? targetMethod, object?[]? args)
    {
        return (string.Equals(targetMethod?.Name, "get_Parameter", StringComparison.Ordinal))
            ? Parameter
            : throw new NotSupportedException(targetMethod?.Name);
    }
}
