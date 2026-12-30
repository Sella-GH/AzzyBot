using System;
using System.Collections.Generic;
using System.Data.Common;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using Microsoft.EntityFrameworkCore.Diagnostics;

namespace AzzyBot.Data.Tests.Services.General;

/// <summary>
/// Stands in for the server of the database: it opens no connection, keeps the text and the values of each command that changes rows and answers with a fixed number of rows.
/// </summary>
public sealed class RecordingDatabaseInterceptor(int changedRows = 1) : IDbConnectionInterceptor, IDbCommandInterceptor
{
    private readonly int _changedRows = changedRows;
    private readonly List<IReadOnlyList<object?>> _commands = [];
    private readonly List<string> _commandTexts = [];

    public IReadOnlyList<IReadOnlyList<object?>> Commands
        => _commands;

    public IReadOnlyList<string> CommandTexts
        => _commandTexts;

    public ValueTask<InterceptionResult> ConnectionOpeningAsync(DbConnection connection, ConnectionEventData eventData, InterceptionResult result, CancellationToken cancellationToken = default)
        => ValueTask.FromResult(InterceptionResult.Suppress());

    public ValueTask<InterceptionResult<int>> NonQueryExecutingAsync(DbCommand command, CommandEventData eventData, InterceptionResult<int> result, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(command);

        _commands.Add([.. command.Parameters.Cast<DbParameter>().Select(static p => p.Value)]);
        _commandTexts.Add(command.CommandText);

        return ValueTask.FromResult(InterceptionResult<int>.SuppressWithResult(_changedRows));
    }
}
