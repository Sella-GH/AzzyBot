using System;
using System.ComponentModel.DataAnnotations;

namespace AzzyBot.Data.Entities;

/// <summary>
/// The base entity for AzzyBot, which holds what the bot itself needs to remember.
/// </summary>
public sealed class AzzyBotEntity
{
    /// <summary>
    /// The database id.
    /// </summary>
    public int Id { get; set; }

    /// <summary>
    /// The UTC time when the database was last cleaned up.
    /// </summary>
    public DateTimeOffset LastDatabaseCleanup { get; set; } = DateTimeOffset.MinValue;

    /// <summary>
    /// The UTC time when the bot last checked for inactive guilds.
    /// </summary>
    public DateTimeOffset LastGuildReminderCheck { get; set; } = DateTimeOffset.MinValue;

    /// <summary>
    /// The UTC time when the bot last checked for updates.
    /// </summary>
    public DateTimeOffset LastUpdateCheck { get; set; } = DateTimeOffset.MinValue;

    /// <summary>
    /// The concurrency token for optimistic concurrency checks.
    /// </summary>
    [Timestamp]
    public uint Version { get; set; }
}
