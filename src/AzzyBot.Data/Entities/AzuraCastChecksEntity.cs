using System;
using System.ComponentModel.DataAnnotations;

namespace AzzyBot.Data.Entities;

/// <summary>
/// Represents the checks for an AzuraCast instance.
/// </summary>
public sealed class AzuraCastChecksEntity
{
    /// <summary>
    /// The database id.
    /// </summary>
    public int Id { get; set; }

    /// <summary>
    /// The state of the check if the instance is online.
    /// </summary>
    public bool ServerStatus { get; set; }

    /// <summary>
    /// The state if an offline instance without the check of <see cref="ServerStatus"/> is asked regularly whether it is back.
    /// </summary>
    public bool ServerStatusWhileOffline { get; set; } = true;

    /// <summary>
    /// The state if a command asks an offline instance without the check of <see cref="ServerStatus"/> whether it is back.
    /// </summary>
    public bool ServerStatusOnCommand { get; set; } = true;

    /// <summary>
    /// The state of the check for instance updates.
    /// </summary>
    public bool Updates { get; set; }

    /// <summary>
    /// The state if the changelog should be added to the check for instance updates.
    /// </summary>
    public bool UpdatesShowChangelog { get; set; }

    /// <summary>
    /// How often the update notification was sent, reset once no update is found.
    /// </summary>
    public int UpdateNotificationCounter { get; set; }

    /// <summary>
    /// The UTC time of the last server status check.
    /// </summary>
    public DateTimeOffset LastServerStatusCheck { get; set; }

    /// <summary>
    /// The UTC time of the last update check.
    /// </summary>
    public DateTimeOffset LastUpdateCheck { get; set; }

    /// <summary>
    /// The concurrency token for optimistic concurrency checks.
    /// </summary>
    [Timestamp]
    public uint Version { get; set; }

    /// <summary>
    /// The database id of the parenting <see cref="AzuraCastEntity"/> database item.
    /// </summary>
    public int AzuraCastId { get; set; }

    /// <summary>
    /// The parenting <see cref="AzuraCastEntity"/> database item.
    /// </summary>
#pragma warning disable MA0191 // Do not use the null-forgiving operator
    public AzuraCastEntity AzuraCast { get; set; } = null!;
#pragma warning restore MA0191 // Do not use the null-forgiving operator
}
