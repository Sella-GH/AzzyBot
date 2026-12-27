using System;
using System.ComponentModel.DataAnnotations;

namespace AzzyBot.Data.Entities;

/// <summary>
/// Represents a station checks entity of an AzuraCast instance.
/// </summary>
public sealed class AzuraCastStationChecksEntity
{
    /// <summary>
    /// The database id.
    /// </summary>
    public int Id { get; set; }

    /// <summary>
    /// Whether the station is checked for changed files, which also enables file caching.
    /// </summary>
    public bool FileChanges { get; set; }

    /// <summary>
    /// The UTC time of the last file changes check.
    /// </summary>
    public DateTimeOffset LastFileChangesCheck { get; set; }

    /// <summary>
    /// The concurrency token for optimistic concurrency checks.
    /// </summary>
    [Timestamp]
    public uint Version { get; set; }

    /// <summary>
    /// The database id of the parenting <see cref="AzuraCastStationEntity"/> database item.
    /// </summary>
    public int StationId { get; set; }

    /// <summary>
    /// The parenting <see cref="AzuraCastStationEntity"/> database item.
    /// </summary>
#pragma warning disable MA0191 // Do not use the null-forgiving operator
    public AzuraCastStationEntity Station { get; set; } = null!;
#pragma warning restore MA0191 // Do not use the null-forgiving operator
}
