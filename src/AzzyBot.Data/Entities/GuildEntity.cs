using System;
using System.ComponentModel.DataAnnotations;

using DSharpPlus.Entities;

using Microsoft.EntityFrameworkCore;

namespace AzzyBot.Data.Entities;

/// <summary>
/// The guild database entity.
/// </summary>
[Index(nameof(UniqueId), IsUnique = true)]
public sealed class GuildEntity
{
    /// <summary>
    /// The database id.
    /// </summary>
    public int Id { get; set; }

    /// <summary>
    /// The <see cref="DiscordGuild"/> id.
    /// </summary>
    public ulong UniqueId { get; set; }

    /// <summary>
    /// The state if the core config was set.
    /// </summary>
    public bool ConfigSet { get; set; }

    /// <summary>
    /// The state if the guild accepted the legal terms.
    /// </summary>
    public bool LegalsAccepted { get; set; }

    /// <summary>
    /// The UTC time when the bot leaves the guild unless the setup is complete by then.
    /// </summary>
    public DateTimeOffset ReminderLeaveDate { get; set; }

    /// <summary>
    /// The UTC time when the channel permissions of the <see cref="DiscordGuild"/> were last checked.
    /// </summary>
    public DateTimeOffset LastPermissionCheck { get; set; }

    /// <summary>
    /// The concurrency token for optimistic concurrency checks.
    /// </summary>
    [Timestamp]
    public uint Version { get; set; }

    /// <summary>
    /// The user-defined preferences of the <see cref="GuildEntity"/> object.
    /// </summary>
    public GuildPreferencesEntity Preferences { get; set; } = new();

    /// <summary>
    /// The <see cref="AzuraCastEntity"/> database item, null where the <see cref="DiscordGuild"/> does not use AzuraCast.
    /// </summary>
    public AzuraCastEntity? AzuraCast { get; set; }

    /// <summary>
    /// The <see cref="MusicStreamingEntity"/> database item, null where the <see cref="DiscordGuild"/> does not use the music streaming service.
    /// </summary>
    public MusicStreamingEntity? MusicStreaming { get; set; }
}
