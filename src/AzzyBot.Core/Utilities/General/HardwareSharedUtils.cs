using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Core.Models.General;

namespace AzzyBot.Core.Utilities.General;

public static class HardwareSharedUtils
{
    #region Constants

    private const string ProcDirectory = "/proc";

    #endregion Constants

    public static bool CheckIfLinuxOs
        => OperatingSystem.IsLinux();

    public static async Task<IReadOnlyDictionary<int, double>> GetSystemCpuAsync(CancellationToken cancellationToken = default)
    {
        const int IdleTime = 3;
        const double Percentage = 100.0;
        const int DelayInMilliseconds = 1000;

        #region Declare local methods

        static double CalculateCpuUsage(long previousIdle, long currentIdle, long previousTotal, long currentTotal) => (1.0 - (double.CreateChecked(currentIdle - previousIdle) / (currentTotal - previousTotal))) * Percentage;

        static long CalculateTimes(long[] times)
        {
            ArgumentOutOfRangeException.ThrowIfNegativeOrZero(times.Length, nameof(times));

            long sum = 0;
            foreach (long time in times)
            {
                sum += time;
            }

            return sum;
        }

        static long[] ConvertToLongArray(string line)
        {
            ArgumentException.ThrowIfNullOrWhiteSpace(line);

            string[] parts = line.Split(' ', StringSplitOptions.RemoveEmptyEntries);
            long[] values = new long[parts.Length - 1];

            for (int i = 1; i < values.Length; i++)
            {
                if (!long.TryParse(parts[i], CultureInfo.InvariantCulture, out values[i - 1]))
                    throw new InvalidOperationException("Could not convert string to long.");
            }

            return values;
        }

        static async Task<Dictionary<int, long[]>> ReadCpuTimesAsync(CancellationToken cancellationToken)
        {
            string[] statLines = await File.ReadAllLinesAsync(Path.Join(ProcDirectory, "stat"), cancellationToken);
            Dictionary<int, long[]> cpuTimes = new()
            {
                // Index 0 is the aggregate of all cores.
                [0] = ConvertToLongArray(statLines[0])
            };

            for (int i = 1; i < statLines.Length; i++)
            {
                // Starting from index 1, each line represents a core.
                if (statLines[i].StartsWith("cpu", StringComparison.OrdinalIgnoreCase))
                {
                    cpuTimes.Add(i, ConvertToLongArray(statLines[i]));
                }
                else
                {
                    break;
                }
            }

            return cpuTimes;
        }

        #endregion Declare local methods

        Dictionary<int, long[]> previousCpuTimes = await ReadCpuTimesAsync(cancellationToken);
        await Task.Delay(DelayInMilliseconds, cancellationToken);
        Dictionary<int, long[]> currentCpuTimes = await ReadCpuTimesAsync(cancellationToken);
        Dictionary<int, double> coreUsages = [with(previousCpuTimes.Count)];

        foreach (KeyValuePair<int, long[]> pair in previousCpuTimes)
        {
            int coreIndex = pair.Key;
            long[] previousCoreTimes = pair.Value;
            long[] currentCoreTimes = currentCpuTimes[coreIndex];

            double coreUsage = CalculateCpuUsage(previousCoreTimes[IdleTime], currentCoreTimes[IdleTime], CalculateTimes(previousCoreTimes), CalculateTimes(currentCoreTimes));

            coreUsages.Add(coreIndex, double.Round(coreUsage, 2, MidpointRounding.ToEven));
        }

        return coreUsages;
    }

    public static async Task<IReadOnlyDictionary<string, double>> GetSystemCpuTemperatureAsync(CancellationToken cancellationToken = default)
    {
        string typeFolderPath = Path.Join("/sys", "class", "thermal");
        if (!Directory.Exists(typeFolderPath))
            return new Dictionary<string, double>(StringComparer.Ordinal);

        Dictionary<string, double> result = [with(StringComparer.Ordinal)];
        foreach (string folder in Directory.GetDirectories(typeFolderPath))
        {
            string typeFilePath = Path.Join(folder, "type");
            if (!File.Exists(typeFilePath))
                continue;

            string content = await File.ReadAllTextAsync(typeFilePath, cancellationToken);

            string type = content switch
            {
                string sensorName when sensorName.StartsWith("pch_", StringComparison.OrdinalIgnoreCase) => "Chipset",
                _ => "CPU"
            };

            string temporaryFilePath = Path.Join(folder, "temp");
            if (!File.Exists(temporaryFilePath))
                continue;

            string tempInfo = await File.ReadAllTextAsync(temporaryFilePath, cancellationToken);

            result.Add(type, double.Round(double.Parse(tempInfo, CultureInfo.InvariantCulture) / 1000.0, MidpointRounding.ToEven));
        }

        return result;
    }

    public static async Task<AppCpuLoad> GetSystemCpuLoadAsync(CancellationToken cancellationToken = default)
    {
        string loadInfoLines = await File.ReadAllTextAsync(Path.Join(ProcDirectory, "loadavg"), cancellationToken);
        string[] loadInfoParts = loadInfoLines.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        double oneMinute = double.Parse(loadInfoParts[0], CultureInfo.InvariantCulture);
        double fiveMinutes = double.Parse(loadInfoParts[1], CultureInfo.InvariantCulture);
        double fifteenMinutes = double.Parse(loadInfoParts[2], CultureInfo.InvariantCulture);

        return new(oneMinute, fiveMinutes, fifteenMinutes);
    }

    public static AppDiskUsage GetSystemDiskUsage()
    {
        DriveInfo drive = Array.Find(DriveInfo.GetDrives(), static d => d.IsReady && string.Equals(d.Name, "/", StringComparison.Ordinal)) ?? throw new InvalidOperationException("Root drive '/' not found.");
        double totalSize = drive.TotalSize / (1024.0 * 1024.0 * 1024.0);
        double totalFreeSpace = drive.TotalFreeSpace / (1024.0 * 1024.0 * 1024.0);
        double totalUsedSpace = totalSize - totalFreeSpace;

        return new(double.Round(totalSize, 2, MidpointRounding.ToEven), double.Round(totalFreeSpace, 2, MidpointRounding.ToEven), double.Round(totalUsedSpace, 2, MidpointRounding.ToEven));
    }

    public static async Task<AppMemoryUsage> GetSystemMemoryUsageAsync(CancellationToken cancellationToken = default)
    {
        string[] memoryInfoLines = await File.ReadAllLinesAsync(Path.Join(ProcDirectory, "meminfo"), cancellationToken);

        return ParseMemoryUsage(memoryInfoLines);
    }

    /// <summary>
    /// Reads the memory usage from the lines of /proc/meminfo.
    /// </summary>
    /// <exception cref="InvalidOperationException">A line that counts holds no number.</exception>
    public static AppMemoryUsage ParseMemoryUsage(IEnumerable<string> memoryInfoLines)
    {
        ArgumentNullException.ThrowIfNull(memoryInfoLines);

        long totalMemoryKilobytes = 0;
        long availableMemoryKilobytes = 0;

        static long ParseValue(string line)
        {
            ArgumentException.ThrowIfNullOrWhiteSpace(line);

            string[] parts = line.Split(' ', StringSplitOptions.RemoveEmptyEntries);

            return (long.TryParse(parts[1], CultureInfo.InvariantCulture, out long value))
                ? value
                : throw new InvalidOperationException("Could not parse value.");
        }

        foreach (string line in memoryInfoLines)
        {
            if (line.StartsWith("MemTotal:", StringComparison.OrdinalIgnoreCase))
            {
                totalMemoryKilobytes = ParseValue(line);
            }
            // MemFree leaves out the caches, which the system releases as soon as a program asks for memory.
            else if (line.StartsWith("MemAvailable:", StringComparison.OrdinalIgnoreCase))
            {
                availableMemoryKilobytes = ParseValue(line);
            }
            else if (totalMemoryKilobytes is > 0 && availableMemoryKilobytes is > 0)
            {
                break;
            }
        }

        double totalMemoryGigabytes = double.Round(totalMemoryKilobytes / (1024.0 * 1024.0), 2, MidpointRounding.ToEven);
        double usedMemoryGigabytes = double.Round((totalMemoryKilobytes - availableMemoryKilobytes) / (1024.0 * 1024.0), 2, MidpointRounding.ToEven);

        return new(totalMemoryGigabytes, usedMemoryGigabytes);
    }

    public static async Task<IReadOnlyDictionary<string, AppNetworkSpeed>> GetSystemNetworkUsageAsync(CancellationToken cancellationToken = default)
    {
        const int DelayInMilliseconds = 1000;
        const int BytesPerKilobit = 125;

        static async Task<Dictionary<string, AppNetworkStats>> ReadNetworkStatsAsync(CancellationToken cancellationToken)
        {
            string[] lines = await File.ReadAllLinesAsync(Path.Join(ProcDirectory, "net", "dev"), cancellationToken);
            Dictionary<string, AppNetworkStats> networkStats = [with(StringComparer.Ordinal)];

            for (int i = 2; i < lines.Length; i++)
            {
                string[] parts = lines[i].Split([' ', ':'], StringSplitOptions.RemoveEmptyEntries);

                if (parts.Length is >= 10)
                {
                    string networkName = parts[0];
                    long receivedBytes = long.Parse(parts[1], CultureInfo.InvariantCulture);
                    long transmittedBytes = long.Parse(parts[9], CultureInfo.InvariantCulture);

                    networkStats.Add(networkName, new(receivedBytes, transmittedBytes));
                }
            }

            return networkStats;
        }

        Dictionary<string, AppNetworkStats> previousNetworkStats = await ReadNetworkStatsAsync(cancellationToken);
        await Task.Delay(DelayInMilliseconds, cancellationToken);
        Dictionary<string, AppNetworkStats> currentNetworkStats = await ReadNetworkStatsAsync(cancellationToken);

        Dictionary<string, AppNetworkSpeed> networkSpeeds = new(previousNetworkStats.Count, StringComparer.Ordinal);
        foreach (KeyValuePair<string, AppNetworkStats> pair in previousNetworkStats)
        {
            string networkName = pair.Key;
            double receivedSpeedKilobits = (currentNetworkStats[networkName].Received - pair.Value.Received) * 8.0 / BytesPerKilobit / (DelayInMilliseconds / 1000.0);
            double transmittedSpeedKilobits = (currentNetworkStats[networkName].Transmitted - pair.Value.Transmitted) * 8.0 / BytesPerKilobit / (DelayInMilliseconds / 1000.0);

            networkSpeeds.Add(networkName, new(double.Round(receivedSpeedKilobits, 2, MidpointRounding.ToEven), double.Round(transmittedSpeedKilobits, 2, MidpointRounding.ToEven)));
        }

        return networkSpeeds;
    }

    public static string GetSystemOs
        => RuntimeInformation.OSDescription;

    public static string GetSystemOsArchitecture
        => RuntimeInformation.OSArchitecture.ToString();

    public static DateTimeOffset GetSystemUptime(in DateTimeOffset now)
        => now.AddMilliseconds(-Environment.TickCount64);
}
