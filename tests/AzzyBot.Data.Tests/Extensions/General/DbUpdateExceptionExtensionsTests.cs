using AzzyBot.Data.Extensions.General;

using Microsoft.EntityFrameworkCore;

using Npgsql;

using Xunit;

namespace AzzyBot.Data.Tests.Extensions.General;

public sealed class DbUpdateExceptionExtensionsTests
{
    [Theory]
    [InlineData("23505", "IX_Guilds_UniqueId", true)]
    [InlineData("23505", "PK_Guilds", false)]
    [InlineData("23503", "FK_AzuraCast_Guilds_GuildId", false)]
    public void OnlyARefusedDuplicateIsAUniqueViolation(string sqlState, string constraintName, bool expected)
    {
        PostgresException refusal = new("refused", "ERROR", "ERROR", sqlState, constraintName: constraintName);
        DbUpdateException exception = new("The change was not saved.", refusal);

        Assert.Equal(expected, exception.IsUniqueViolation);
    }
}
