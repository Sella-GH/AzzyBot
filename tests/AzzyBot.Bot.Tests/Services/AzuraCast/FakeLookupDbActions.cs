using System;
using System.Collections.Generic;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

/// <summary>
/// Stands in for the reads of a lookup and the change of a station, so that no test needs a database.
/// Every other call of the interface fails the test.
/// </summary>
public class FakeLookupDbActions : DispatchProxy
{
    public AzuraCastEntity? AzuraCast { get; set; }
    public AzuraCastStationEntity? Station { get; set; }
    public GuildEntity? Guild { get; set; }
    public bool StoresStation { get; set; }

    /// <summary>
    /// Gets the arguments of each read in the order of the calls.
    /// </summary>
    public IList<object?[]> Reads { get; } = [];

    protected override object? Invoke(MethodInfo? targetMethod, object?[]? args)
    {
        Reads.Add(args ?? []);

        return targetMethod?.Name switch
        {
            nameof(IDbActions.ReadAzuraCastAsync) => Task.FromResult(AzuraCast),
            nameof(IDbActions.ReadAzuraCastStationAsync) => Task.FromResult(Station),
            nameof(IDbActions.ReadGuildAsync) => Task.FromResult(Guild),
            nameof(IDbActions.UpdateAzuraCastStationAsync) => Task.FromResult(StoresStation),
            _ => throw new NotSupportedException(targetMethod?.Name)
        };
    }
}
