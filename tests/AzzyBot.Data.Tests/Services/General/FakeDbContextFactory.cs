using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;

namespace AzzyBot.Data.Tests.Services.General;

public sealed class FakeDbContextFactory(IInterceptor interceptor) : IDbContextFactory<AzzyDbContext>
{
    public AzzyDbContext CreateDbContext()
        => new(new DbContextOptionsBuilder<AzzyDbContext>().UseNpgsql().AddInterceptors(interceptor).Options);
}
