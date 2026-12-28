using System;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Data.Services.General;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

/// <summary>
/// Stands in for the writes of a ping, so that no test needs a database.
/// Every other call of the interface fails the test.
/// </summary>
public class FakePingDbActions : DispatchProxy
{
    protected override object? Invoke(MethodInfo? targetMethod, object?[]? args)
    {
        return targetMethod?.Name switch
        {
            nameof(IDbActions.UpdateAzuraCastAsync) => Task.FromResult(0),
            nameof(IDbActions.UpdateAzuraCastChecksAsync) => Task.CompletedTask,
            _ => throw new NotSupportedException(targetMethod?.Name)
        };
    }
}
