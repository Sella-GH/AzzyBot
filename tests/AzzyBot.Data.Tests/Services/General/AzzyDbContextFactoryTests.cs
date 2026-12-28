using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using Microsoft.EntityFrameworkCore;

using Xunit;

namespace AzzyBot.Data.Tests.Services.General;

public sealed class AzzyDbContextFactoryTests
{
    [Fact]
    public void TheModelIsBuiltWithoutSettingsAndWithoutADatabase()
    {
        using AzzyDbContext context = new AzzyDbContextFactory().CreateDbContext([]);

        Assert.True(context.Database.IsNpgsql());
        Assert.Null(context.Database.GetConnectionString());
        Assert.NotNull(context.Model.FindEntityType(typeof(GuildEntity)));
    }
}
