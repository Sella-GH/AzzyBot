using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Serialization.General;
using AzzyBot.Bot.Settings;
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Settings;

using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace AzzyBot.Bot.Services.General;

internal sealed class CoreServiceHost(ILogger<CoreServiceHost> logger, IOptions<AzzyBotSettings> azzySettings, IOptions<DatabaseSettings> dbSettings, IOptions<DiscordStatusSettings> discordSettings, IOptions<MusicStreamingSettings> musicStreamingSettings, IOptions<CoreUpdaterSettings> updaterSettings, IDbContextFactory<AzzyDbContext> dbContextFactory) : ICoreServiceHost
{
    private readonly ILogger<CoreServiceHost> _logger = logger;
    private readonly AzzyBotSettings _azzySettings = azzySettings.Value;
    private readonly CoreUpdaterSettings _updaterSettings = updaterSettings.Value;
    private readonly DatabaseSettings _dbSettings = dbSettings.Value;
    private readonly DiscordStatusSettings _discordSettings = discordSettings.Value;
    private readonly MusicStreamingSettings _musicStreamingSettings = musicStreamingSettings.Value;
    private readonly IDbContextFactory<AzzyDbContext> _dbContextFactory = dbContextFactory;

    public async Task StartAsync(CancellationToken cancellationToken)
    {
        string name = SoftwareSharedUtils.GetAppName;
        string version = SoftwareSharedUtils.GetAppVersion;
        string architecture = HardwareSharedUtils.GetSystemOsArchitecture;
        string os = HardwareSharedUtils.GetSystemOs;
        string dotnet = SoftwareSharedUtils.GetAppDotNetVersion;

        _logger.BotStarting(name, version, os, architecture, dotnet);

        // The work of the start is not stopped: the host logs a cancelled start as a failure, and a half re-encrypted setup cannot start again.
        await EnsureAzzyBotDbTableIsCreatedAsync();
        if (!string.IsNullOrWhiteSpace(_dbSettings.NewEncryptionKey) && (!string.Equals(_dbSettings.NewEncryptionKey, _dbSettings.EncryptionKey, StringComparison.Ordinal)))
            await ReencryptDatabaseAsync();
    }

    public async Task StopAsync(CancellationToken cancellationToken)
    {
        _logger.BotStopping();

        await Task.CompletedTask;
    }

    private async Task EnsureAzzyBotDbTableIsCreatedAsync()
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        if (await dbContext.AzzyBot.AnyAsync(CancellationToken.None))
            return;

        try
        {
            await dbContext.AzzyBot.AddAsync(new AzzyBotEntity(), CancellationToken.None);

            await dbContext.SaveChangesAsync(CancellationToken.None);
        }
        catch (Exception exception) when (exception is DbUpdateConcurrencyException or DbUpdateException)
        {
            throw new InvalidOperationException("An error occurred while creating the AzzyBot table.", exception);
        }
    }

    private Task ReencryptDatabaseAsync()
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(_dbSettings.EncryptionKey, nameof(dbSettings));
        ArgumentException.ThrowIfNullOrWhiteSpace(_dbSettings.NewEncryptionKey, nameof(dbSettings));
        ArgumentException.ThrowIfNullOrWhiteSpace(_azzySettings.SettingsFile, nameof(azzySettings));

        return ReencryptDatabaseCoreAsync(_dbSettings.NewEncryptionKey, _azzySettings.SettingsFile);
    }

    private async Task ReencryptDatabaseCoreAsync(string newKey, string settingsFile)
    {
        _logger.DatabaseReencryptionStart();

        byte[] newEncryptionKey = Encoding.UTF8.GetBytes(newKey);
        try
        {
            await ReencryptStoredValuesAsync(newEncryptionKey);
            Crypto.SetEncryptionKey(newEncryptionKey);
        }
        finally
        {
            CryptographicOperations.ZeroMemory(newEncryptionKey);
        }

        _dbSettings.EncryptionKey = newKey;
        _dbSettings.NewEncryptionKey = string.Empty;

        AppSettingsModel appSettings = new()
        {
            AzzyBotSettings = _azzySettings,
            DatabaseSettings = _dbSettings,
            DiscordStatusSettings = _discordSettings,
            MusicStreamingSettings = _musicStreamingSettings,
            CoreUpdaterSettings = _updaterSettings
        };

        string json = JsonSerializer.Serialize(appSettings, JsonSourceGen.Default.AppSettingsModel);
        await FileSharedUtils.WriteToFileAsync(settingsFile, json, CancellationToken.None);

        _logger.DatabaseReencryptionComplete();
    }

    private async Task ReencryptStoredValuesAsync(byte[] newEncryptionKey)
    {
        await using AzzyDbContext dbContext = _dbContextFactory.CreateDbContext();

        List<AzuraCastEntity> azuraCast = await dbContext.AzuraCast.ToListAsync(CancellationToken.None);
        List<AzuraCastStationEntity> azuraCastStations = await dbContext.AzuraCastStations.Where(static e => !string.IsNullOrEmpty(e.ApiKey)).ToListAsync(CancellationToken.None);

        try
        {
            foreach (AzuraCastEntity entity in azuraCast)
            {
                if (!string.IsNullOrEmpty(entity.BaseUrl))
                {
                    entity.BaseUrl = Crypto.Decrypt(entity.BaseUrl);
                    entity.BaseUrl = Crypto.Encrypt(entity.BaseUrl, newEncryptionKey);
                }

                if (!string.IsNullOrEmpty(entity.AdminApiKey))
                {
                    entity.AdminApiKey = Crypto.Decrypt(entity.AdminApiKey);
                    entity.AdminApiKey = Crypto.Encrypt(entity.AdminApiKey, newEncryptionKey);
                }
            }

            foreach (AzuraCastStationEntity entity in azuraCastStations)
            {
                entity.ApiKey = Crypto.Decrypt(entity.ApiKey);
                entity.ApiKey = Crypto.Encrypt(entity.ApiKey, newEncryptionKey);
            }

            await dbContext.SaveChangesAsync(CancellationToken.None);
        }
        catch (Exception exception) when (exception is DbUpdateConcurrencyException or DbUpdateException)
        {
            throw new InvalidOperationException("An error occurred while re-encrypting the database.", exception);
        }
    }
}
