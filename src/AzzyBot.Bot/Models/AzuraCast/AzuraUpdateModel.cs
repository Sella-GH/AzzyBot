using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the update information for AzuraCast.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraUpdateModel
{
    /// <summary>
    /// The current release version of AzuraCast.
    /// </summary>
    public string? CurrentRelease { get; init; }

    /// <summary>
    /// The latest release version of AzuraCast.
    /// </summary>
    public string? LatestRelease { get; init; }

    /// <summary>
    /// Whether the current release is rolling release and needs updates.
    /// </summary>
    public bool NeedsRollingUpdate { get; init; }

    /// <summary>
    /// Whether the current release is stable release and needs updates.
    /// </summary>
    public bool NeedsReleaseUpdate { get; init; }

    /// <summary>
    /// The number of rolling updates available for the current release.
    /// </summary>
    public int RollingUpdatesAvailable { get; init; }

    /// <summary>
    /// Whether the current rolling release can be switched to a stable release.
    /// </summary>
    public bool CanSwitchToStable { get; init; }
}
