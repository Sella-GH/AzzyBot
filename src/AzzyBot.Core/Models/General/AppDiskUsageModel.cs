namespace AzzyBot.Core.Models.General;

/// <summary>
/// Represents the disk usage of the hardware.
/// </summary>
public sealed record class AppDiskUsageModel
{
    /// <summary>
    /// The total size of the disk.
    /// </summary>
    public double TotalSize { get; init; }

    /// <summary>
    /// The total free space on the disk.
    /// </summary>
    public double TotalFreeSpace { get; init; }

    /// <summary>
    /// The total used space on the disk.
    /// </summary>
    public double TotalUsedSpace { get; init; }

    public AppDiskUsageModel(double totalSize, double totalFreeSpace, double totalUsedSpace)
    {
        TotalSize = totalSize;
        TotalFreeSpace = totalFreeSpace;
        TotalUsedSpace = totalUsedSpace;
    }
}
