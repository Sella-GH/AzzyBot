using System;
using System.Collections.Generic;
using System.ComponentModel.DataAnnotations;

using Microsoft.EntityFrameworkCore;

namespace AzzyBot.Data.Entities;

/// <summary>
/// Represents a station of an AzuraCast instance.
/// </summary>
[Index(nameof(AzuraCastId), nameof(StationId), IsUnique = true)]
public sealed class AzuraCastStationEntity
{
    /// <summary>
    /// The list behind <see cref="Requests"/>, which Entity Framework Core finds by its name and fills.
    /// </summary>
    private readonly List<AzuraCastStationRequestEntity> _requests = [];

    /// <summary>
    /// The database id.
    /// </summary>
    public int Id { get; set; }

    /// <summary>
    /// The AzuraCast internal station id, which is unique within the instance.
    /// </summary>
    public int StationId { get; set; }

    /// <summary>
    /// The API key of the station, stored encrypted, and empty where the administrative key of the <see cref="AzuraCastEntity"/> is used.
    /// </summary>
    public string ApiKey { get; set; } = string.Empty;

    /// <summary>
    /// The associated <see cref="AzuraCastStationChecksEntity"/> database item of the station.
    /// </summary>
    public AzuraCastStationChecksEntity Checks { get; set; } = new();

    /// <summary>
    /// The user-defined preferences of the <see cref="AzuraCastStationEntity"/> object.
    /// </summary>
    public AzuraCastStationPreferencesEntity Preferences { get; set; } = new();

    /// <summary>
    /// A list of the associated <see cref="AzuraCastStationRequestEntity"/> database items.
    /// </summary>
    public IReadOnlyCollection<AzuraCastStationRequestEntity> Requests
        => _requests;

    /// <summary>
    /// The UTC time when a song was last skipped.
    /// </summary>
    public DateTimeOffset LastSkipTime { get; set; }

    /// <summary>
    /// The UTC time when a song was last requested.
    /// </summary>
    public DateTimeOffset LastRequestTime { get; set; }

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
