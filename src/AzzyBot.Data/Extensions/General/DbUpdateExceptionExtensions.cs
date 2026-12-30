using System;
using System.Diagnostics.CodeAnalysis;

using Microsoft.EntityFrameworkCore;

using Npgsql;

namespace AzzyBot.Data.Extensions.General;

[SuppressMessage("Design", "CA1034:Nested types should not be visible", Justification = "https://github.com/dotnet/sdk/issues/51681")]
public static class DbUpdateExceptionExtensions
{
    extension(DbUpdateException exception)
    {
        /// <summary>
        /// Whether the database refused the change because a row with the same unique value exists.
        /// </summary>
        /// <remarks>
        /// A primary key does not count, because the database assigns it: a refusal there is a fault of the database and no row that exists already.
        /// </remarks>
        public bool IsUniqueViolation
            => exception?.InnerException is PostgresException refusal
                && string.Equals(refusal.SqlState, PostgresErrorCodes.UniqueViolation, StringComparison.Ordinal)
                && refusal.ConstraintName?.StartsWith("PK_", StringComparison.Ordinal) is not true;
    }
}
