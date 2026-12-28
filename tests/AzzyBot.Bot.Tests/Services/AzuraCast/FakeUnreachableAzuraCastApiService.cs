using System;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

/// <summary>
/// Stands in for the API of an instance that cannot be reached. The read of its status fails with the given exception.
/// </summary>
public class FakeUnreachableAzuraCastApiService : DispatchProxy
{
    public Exception? Failure { get; set; }

    protected override object? Invoke(MethodInfo? targetMethod, object?[]? args)
    {
        if (targetMethod?.Name is not nameof(IAzuraCastApiService.GetInstanceStatusAsync) || Failure is null)
            throw new NotSupportedException(targetMethod?.Name);

        return Task.FromException<AzuraStatus?>(Failure);
    }
}
