using System;
using System.Diagnostics.CodeAnalysis;
using System.IO;
using System.Text;

using AzzyBot.Core.Utilities;
using AzzyBot.Data.Services;
using AzzyBot.Data.Services.Interfaces;
using AzzyBot.Data.Settings;

using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

using Npgsql;

namespace AzzyBot.Data.Extensions;

[SuppressMessage("Design", "CA1034:Nested types should not be visible", Justification = "https://github.com/dotnet/sdk/issues/51681")]
public static class IServiceCollectionExtensions
{
    extension(IServiceCollection services)
    {
        public void AzzyBotDataServices(DatabaseSettings settings)
        {
            ArgumentNullException.ThrowIfNull(settings);

            // Set the encryption key
            Crypto.SetEncryptionKey(Encoding.UTF8.GetBytes(settings.EncryptionKey));

            #region Local Methods

            static string GetConnectionString(string host, int port, string user, string password, string database, bool useSsl, SslMode sslMode, SslNegotiation sslNegotiation, string? sslRootCert, string? sslClientCert, string? sslClientPassword)
            {
                NpgsqlConnectionStringBuilder builder = [];
                builder.Host = host;
                builder.Port = port;
                builder.Username = user;
                builder.Password = password;
                builder.Database = database;

                if (useSsl)
                {
                    builder.SslMode = sslMode;
                    builder.SslNegotiation = sslNegotiation;
                    const string CertificatesDir = "Certificates";

                    if (!string.IsNullOrWhiteSpace(sslRootCert))
                        builder.RootCertificate = Path.Combine(CertificatesDir, sslRootCert);

                    if (!string.IsNullOrWhiteSpace(sslClientCert))
                        builder.SslCertificate = Path.Combine(CertificatesDir, sslClientCert);

                    if (!string.IsNullOrWhiteSpace(sslClientPassword))
                        builder.SslPassword = Path.Combine(CertificatesDir, sslClientPassword);
                }

                return builder.ConnectionString;
            }

            #endregion Local Methods

            string connectionString = GetConnectionString(settings.Host, settings.Port, settings.User, settings.Password, settings.DatabaseName, settings.UseSsl, settings.SslMode, settings.SslNegotiation, settings.SslRootCert, settings.SslCert, settings.SslPassword);
#if DEBUG
            services.AddPooledDbContextFactory<AzzyDbContext>(o => o.UseNpgsql(connectionString, o => o.EnableRetryOnFailure().SetPostgresVersion(settings.DatabaseVersion)).EnableSensitiveDataLogging(true));
#else
            services.AddPooledDbContextFactory<AzzyDbContext>(o => o.UseNpgsql(connectionString, o => o.EnableRetryOnFailure().SetPostgresVersion(settings.DatabaseVersion)));
#endif
            services.AddSingleton<IDbActions, DbActions>();
            services.AddSingleton<IDbMaintenance, DbMaintenance>();
        }
    }
}
