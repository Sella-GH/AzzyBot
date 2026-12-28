using System;
using System.Collections.Generic;
using System.Data.Common;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using Microsoft.EntityFrameworkCore.Diagnostics;

namespace AzzyBot.Data.Tests.Services.General;

/// <summary>
/// Stands in for the server of the database: it opens no connection and keeps the values of each command that changes rows.
/// </summary>
public sealed class RecordingDatabaseInterceptor : IDbConnectionInterceptor, IDbCommandInterceptor
{
    private readonly List<IReadOnlyList<object?>> _commands = [];

    public IReadOnlyList<IReadOnlyList<object?>> Commands
        => _commands;

    public ValueTask<InterceptionResult> ConnectionOpeningAsync(DbConnection connection, ConnectionEventData eventData, InterceptionResult result, CancellationToken cancellationToken = default)
        => ValueTask.FromResult(InterceptionResult.Suppress());

    public ValueTask<InterceptionResult<int>> NonQueryExecutingAsync(DbCommand command, CommandEventData eventData, InterceptionResult<int> result, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(command);

        _commands.Add([.. command.Parameters.Cast<DbParameter>().Select(static p => p.Value)]);

        return ValueTask.FromResult(InterceptionResult<int>.SuppressWithResult(1));
    }
}
