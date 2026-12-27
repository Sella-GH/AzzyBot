using System.Collections.Generic;
using System.ComponentModel.DataAnnotations;
using System.Diagnostics.CodeAnalysis;

namespace AzzyBot.Data.Entities;

/// <summary>
/// Represents an AzuraCast instance.
/// </summary>
[SuppressMessage("Design", "CA1056:URI-like properties should not be strings", Justification = "Entity Framework Core is unable to handle Uri")]
public sealed class AzuraCastEntity
{
    /// <summary>
    /// The list behind <see cref="Stations"/>, which Entity Framework Core finds by its name and fills.
    /// </summary>
    private readonly List<AzuraCastStationEntity> _stations = [];

    /// <summary>
    /// The database id.
    /// </summary>
    public int Id { get; set; }

    /// <summary>
    /// The base URL of the AzuraCast instance, stored encrypted.
    /// </summary>
    public string BaseUrl { get; set; } = string.Empty;

    /// <summary>
    /// The administrative API key of the AzuraCast instance, stored encrypted.
    /// </summary>
    public string AdminApiKey { get; set; } = string.Empty;

    /// <summary>
    /// The state if the station is online or offline.
    /// </summary>
    public bool IsOnline { get; set; }

    /// <summary>
    /// The associated <see cref="AzuraCastChecksEntity"/> of the instance.
    /// </summary>
    public AzuraCastChecksEntity Checks { get; set; } = new();

    /// <summary>
    /// The user-defined preferences of the <see cref="AzuraCastEntity"/> object.
    /// </summary>
    public AzuraCastPreferencesEntity Preferences { get; set; } = new();

    /// <summary>
    /// The associated <see cref="AzuraCastStationEntity"/> database items.
    /// </summary>
    public IReadOnlyCollection<AzuraCastStationEntity> Stations
        => _stations;

    /// <summary>
    /// The concurrency token for optimistic concurrency checks.
    /// </summary>
    [Timestamp]
    public uint Version { get; set; }

    /// <summary>
    /// The database id of the parenting <see cref="GuildEntity"/> database item.
    /// </summary>
    public int GuildId { get; set; }

    /// <summary>
    /// The parenting <see cref="GuildEntity"/> database item.
    /// </summary>
#pragma warning disable MA0191 // Do not use the null-forgiving operator
    public GuildEntity Guild { get; set; } = null!;
#pragma warning restore MA0191 // Do not use the null-forgiving operator
}
