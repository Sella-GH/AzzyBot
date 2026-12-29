using System;
using System.Diagnostics.CodeAnalysis;
using System.IO;
using System.Security.Cryptography;
using System.Text;

using AzzyBot.Core.Services.General;
using AzzyBot.Data.Services.General;
using AzzyBot.Data.Settings;

using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

using Npgsql;

namespace AzzyBot.Data.Extensions.General;

[SuppressMessage("Design", "CA1034:Nested types should not be visible", Justification = "https://github.com/dotnet/sdk/issues/51681")]
public static class IServiceCollectionExtensions
{
    extension(IServiceCollection services)
    {
        public void AzzyBotDataServices(DatabaseSettings settings, string contentRootPath)
        {
            ArgumentNullException.ThrowIfNull(settings);

            byte[] encryptionKey = Encoding.UTF8.GetBytes(settings.EncryptionKey);
            try
            {
                Crypto.SetEncryptionKey(encryptionKey);
            }
            finally
            {
                CryptographicOperations.ZeroMemory(encryptionKey);
            }

            #region Local Methods

            static string GetConnectionString(string host, int port, string user, string password, string database, bool useSsl, SslMode sslMode, SslNegotiation sslNegotiation, string? sslRootCertificate, string? sslClientCertificate, string? sslClientPassword, string contentRootPath)
            {
                NpgsqlConnectionStringBuilder builder = [];
                builder.Host = host;
                builder.Port = port;
                builder.Username = user;
                builder.Password = password;
                builder.Database = database;

                // The driver otherwise tries Kerberos at each new connection, and the library for it on Alpine crashes the process when two connections open at the same time.
                builder.GssEncryptionMode = GssEncryptionMode.Disable;

                if (useSsl)
                {
                    builder.SslMode = sslMode;
                    builder.SslNegotiation = sslNegotiation;
                    const string CertificatesDirectory = "Certificates";
                    string certificatesPath = Path.GetFullPath(CertificatesDirectory, contentRootPath);

                    if (!string.IsNullOrWhiteSpace(sslRootCertificate))
                        builder.RootCertificate = Path.GetFullPath(sslRootCertificate, certificatesPath);

                    if (!string.IsNullOrWhiteSpace(sslClientCertificate))
                        builder.SslCertificate = Path.GetFullPath(sslClientCertificate, certificatesPath);

                    if (!string.IsNullOrWhiteSpace(sslClientPassword))
                        builder.SslPassword = sslClientPassword;
                }

                return builder.ConnectionString;
            }

            #endregion Local Methods

            string connectionString = GetConnectionString(settings.Host, settings.Port, settings.User, settings.Password, settings.DatabaseName, settings.UseSsl, settings.SslMode, settings.SslNegotiation, settings.SslRootCert, settings.SslCert, settings.SslPassword, contentRootPath);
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
