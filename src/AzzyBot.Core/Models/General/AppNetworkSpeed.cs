namespace AzzyBot.Core.Models.General;

/// <summary>
/// Represents the network speed of the hardware.
/// </summary>
public sealed record class AppNetworkSpeed
{
    /// <summary>
    /// The amount of data received.
    /// </summary>
    public double Received { get; init; }

    /// <summary>
    /// The amount of data transmitted.
    /// </summary>
    public double Transmitted { get; init; }

    public AppNetworkSpeed(double received, double transmitted)
    {
        Received = received;
        Transmitted = transmitted;
    }
}
