namespace AzzyBot.Core.Models.General;

/// <summary>
/// Represents the memory usage of the hardware.
/// </summary>
public sealed record class AppMemoryUsage
{
    /// <summary>
    /// Total memory available.
    /// </summary>
    public double Total { get; init; }

    /// <summary>
    /// Memory used.
    /// </summary>
    public double Used { get; init; }

    public AppMemoryUsage(double total, double used)
    {
        Total = total;
        Used = used;
    }
}
