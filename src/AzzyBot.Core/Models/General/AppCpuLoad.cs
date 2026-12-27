namespace AzzyBot.Core.Models.General;

/// <summary>
/// Represents the CPU load of the hardware.
/// </summary>
public sealed record class AppCpuLoad
{
    /// <summary>
    /// The CPU load for the last minute.
    /// </summary>
    public double OneMinute { get; init; }

    /// <summary>
    /// The CPU load for the last five minutes.
    /// </summary>
    public double FiveMinutes { get; init; }

    /// <summary>
    /// The CPU load for the last fifteen minutes.
    /// </summary>
    public double FifteenMinutes { get; init; }

    public AppCpuLoad(double oneMinute, double fiveMinutes, double fifteenMinutes)
    {
        OneMinute = oneMinute;
        FiveMinutes = fiveMinutes;
        FifteenMinutes = fifteenMinutes;
    }
}
