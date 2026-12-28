using System;
using System.Diagnostics.CodeAnalysis;

using AzzyBot.Bot.Settings.Validators;
using AzzyBot.Data.Settings;

using Microsoft.Extensions.Options;

using Xunit;

namespace AzzyBot.Bot.Tests.Settings.Validators;

public sealed class DatabaseSettingsValidatorTests
{
    private readonly DatabaseSettingsValidator _validator = new();

    [SuppressMessage("Design", "MA0191:Do not use the null-forgiving operator", Justification = "A null in the settings file reaches the property although its type has none (2026-12-28).")]
    private ValidateOptionsResult Validate(int key, int port, int user, int password, int databaseName)
    {
        DatabaseSettings settings = new()
        {
            EncryptionKey = new(c: 'k', count: key),
            Port = port,
            User = new(c: 'u', count: user),
            Password = (password is < 0) ? null! : new(c: 'p', count: password),
            DatabaseName = new(c: 'd', count: databaseName)
        };

        return _validator.Validate(name: null, settings);
    }

    [Theory]
    [InlineData(32, 0, 1, 1, 1)]
    [InlineData(32, 65535, 63, 1000, 63)]
    public void SettingsAtTheirLimitsPass(int key, int port, int user, int password, int databaseName)
        => Assert.True(Validate(key, port, user, password, databaseName).Succeeded);

    [Theory]
    [InlineData(31, 1, 1, 1, 1, nameof(DatabaseSettings.EncryptionKey))]
    [InlineData(33, 1, 1, 1, 1, nameof(DatabaseSettings.EncryptionKey))]
    [InlineData(32, -1, 1, 1, 1, nameof(DatabaseSettings.Port))]
    [InlineData(32, 65536, 1, 1, 1, nameof(DatabaseSettings.Port))]
    [InlineData(32, 1, 0, 1, 1, nameof(DatabaseSettings.User))]
    [InlineData(32, 1, 64, 1, 1, nameof(DatabaseSettings.User))]
    [InlineData(32, 1, 1, -1, 1, nameof(DatabaseSettings.Password))]
    [InlineData(32, 1, 1, 0, 1, nameof(DatabaseSettings.Password))]
    [InlineData(32, 1, 1, 1001, 1, nameof(DatabaseSettings.Password))]
    [InlineData(32, 1, 1, 1, 0, nameof(DatabaseSettings.DatabaseName))]
    [InlineData(32, 1, 1, 1, 64, nameof(DatabaseSettings.DatabaseName))]
    public void ASettingPastItsLimitFails(int key, int port, int user, int password, int databaseName, string property)
    {
        ValidateOptionsResult result = Validate(key, port, user, password, databaseName);

        Assert.True(result.Failed);
        Assert.Contains(property, Assert.Single(result.Failures), StringComparison.Ordinal);
    }
}
