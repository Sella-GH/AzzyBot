using System;
using System.IO;
using System.Threading.Tasks;

using AzzyBot.Core.Services.General;
using AzzyBot.Data.Extensions.General;
using AzzyBot.Data.Settings;

using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

using Npgsql;

using Xunit;

namespace AzzyBot.Data.Tests.Extensions.General;

/// <summary>
/// The registration sets the encryption key of the process, which other tests encrypt with, so they do not run at the same time.
/// </summary>
[Collection(nameof(Crypto))]
public sealed class IServiceCollectionExtensionsTests
{
    [Fact]
    public async Task TheConnectionTakesThePasswordAsItIsAndTheCertificatesFromTheirFolderAsync()
    {
        string contentRoot = AppContext.BaseDirectory;
        string clientCertificate = Path.GetFullPath("client.crt", Path.GetTempPath());
        DatabaseSettings settings = new()
        {
            EncryptionKey = new('k', 32),
            UseSsl = true,
            SslRootCert = "root.crt",
            SslCert = clientCertificate,
            SslPassword = "certificate password"
        };
        ServiceCollection services = [];

        services.AzzyBotDataServices(settings, contentRoot);

        await using ServiceProvider provider = Assert.IsType<ServiceProvider>(new DefaultServiceProviderFactory().CreateServiceProvider(services));
        await using AzzyDbContext database = await provider.GetRequiredService<IDbContextFactory<AzzyDbContext>>().CreateDbContextAsync(TestContext.Current.CancellationToken);
        NpgsqlConnectionStringBuilder connection = [with(database.Database.GetConnectionString())];
        Assert.Equal("certificate password", connection.SslPassword);
        Assert.Equal(Path.Join(contentRoot, "Certificates", "root.crt"), connection.RootCertificate);
        Assert.Equal(clientCertificate, connection.SslCertificate);
    }
}
