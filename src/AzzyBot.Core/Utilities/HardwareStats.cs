using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading.Tasks;

using AzzyBot.Core.Models;

namespace AzzyBot.Core.Utilities;

public static class HardwareStats
{
    #region Constants

    private const string ProcDir = "/proc";

    #endregion Constants

    public static bool CheckIfLinuxOs
        => OperatingSystem.IsLinux();

    public static async Task<IReadOnlyDictionary<int, double>> GetSystemCpuAsync()
    {
        // Declare some variable stuff
        const int IdleTime = 3;
        const double Percentage = 100.0;
        const int DelayInMs = 1000;

        #region Declare local methods

        static double CalculateCpuUsage(long prevIdle, long currIdle, long prevTotal, long currTotal) => (1.0 - (double.CreateChecked(currIdle - prevIdle) / (currTotal - prevTotal))) * Percentage;

        static long CalculateTimes(long[] times)
        {
            ArgumentOutOfRangeException.ThrowIfNegativeOrZero(times.Length);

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

        static async Task<Dictionary<int, long[]>> ReadCpuTimesAsync()
        {
            string[] statLines = await File.ReadAllLinesAsync(Path.Combine(ProcDir, "stat"));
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

        Dictionary<int, long[]> prevCpuTimes = await ReadCpuTimesAsync();
        await Task.Delay(DelayInMs);
        Dictionary<int, long[]> currCpuTimes = await ReadCpuTimesAsync();
        Dictionary<int, double> coreUsages = [with(prevCpuTimes.Count)];

        foreach (KeyValuePair<int, long[]> kvp in prevCpuTimes)
        {
            int coreIndex = kvp.Key;
            long[] prevCoreTimes = kvp.Value;
            long[] currCoreTimes = currCpuTimes[coreIndex];

            double coreUsage = CalculateCpuUsage(prevCoreTimes[IdleTime], currCoreTimes[IdleTime], CalculateTimes(prevCoreTimes), CalculateTimes(currCoreTimes));

            coreUsages.Add(coreIndex, Math.Round(coreUsage, 2, MidpointRounding.ToEven));
        }

        return coreUsages;
    }

    public static async Task<IReadOnlyDictionary<string, double>> GetSystemCpuTempAsync()
    {
        string typeFolderPath = Path.Combine("/sys", "class", "thermal");
        if (!Directory.Exists(typeFolderPath))
            return new Dictionary<string, double>(StringComparer.Ordinal);

        Dictionary<string, double> result = [with(StringComparer.Ordinal)];
        foreach (string folder in Directory.GetDirectories(typeFolderPath))
        {
            string typeFilePath = Path.Combine(folder, "type");
            if (!File.Exists(typeFilePath))
                continue;

            string content = await File.ReadAllTextAsync(typeFilePath);

            // This can be extendend when needed
            string type = content switch
            {
                string c when c.StartsWith("pch_", StringComparison.OrdinalIgnoreCase) => "Chipset",
                _ => "CPU"
            };

            string tempFilePath = Path.Combine(folder, "temp");
            if (!File.Exists(tempFilePath))
                continue;

            string tempInfo = await File.ReadAllTextAsync(tempFilePath);

            result.Add(type, Math.Round(double.Parse(tempInfo, CultureInfo.InvariantCulture) / 1000.0, MidpointRounding.ToEven));
        }

        return result;
    }

    public static async Task<AppCpuLoadModel> GetSystemCpuLoadAsync()
    {
        string loadInfoLines = await File.ReadAllTextAsync(Path.Combine(ProcDir, "loadavg"));
        string[] loadInfoParts = loadInfoLines.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        double oneMin = double.Parse(loadInfoParts[0], CultureInfo.InvariantCulture);
        double fiveMin = double.Parse(loadInfoParts[1], CultureInfo.InvariantCulture);
        double fifteenMin = double.Parse(loadInfoParts[2], CultureInfo.InvariantCulture);

        return new(oneMin, fiveMin, fifteenMin);
    }

    public static AppDiskUsageModel GetSystemDiskUsage()
    {
        DriveInfo drive = Array.Find(DriveInfo.GetDrives(), static d => d.IsReady && string.Equals(d.Name, "/", StringComparison.Ordinal)) ?? throw new InvalidOperationException("Root drive '/' not found.");
        double totalSize = drive.TotalSize / (1024.0 * 1024.0 * 1024.0);
        double totalFreeSpace = drive.TotalFreeSpace / (1024.0 * 1024.0 * 1024.0);
        double totalUsedSpace = totalSize - totalFreeSpace;

        return new(Math.Round(totalSize, 2, MidpointRounding.ToEven), Math.Round(totalFreeSpace, 2, MidpointRounding.ToEven), Math.Round(totalUsedSpace, 2, MidpointRounding.ToEven));
    }

    public static async Task<AppMemoryUsageModel> GetSystemMemoryUsageAsync()
    {
        string[] memoryInfoLines = await File.ReadAllLinesAsync(Path.Combine(ProcDir, "meminfo"));
        long memTotalKb = 0;
        long memFreeKb = 0;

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
                memTotalKb = ParseValue(line);
            }
            else if (line.StartsWith("MemFree:", StringComparison.OrdinalIgnoreCase))
            {
                memFreeKb = ParseValue(line);
            }
            else if (memTotalKb > 0 && memFreeKb > 0)
            {
                break;
            }
        }

        double memTotalGb = Math.Round(memTotalKb / (1024.0 * 1024.0), 2, MidpointRounding.ToEven);
        double memUsedGb = Math.Round((memTotalKb - memFreeKb) / (1024.0 * 1024.0), 2, MidpointRounding.ToEven);

        return new(memTotalGb, memUsedGb);
    }

    public static async Task<IReadOnlyDictionary<string, AppNetworkSpeedModel>> GetSystemNetworkUsageAsync()
    {
        const int DelayInMs = 1000;
        const int BytesPerKbit = 125;

        static async Task<Dictionary<string, AppNetworkStatsModel>> ReadNetworkStatsAsync()
        {
            string[] lines = await File.ReadAllLinesAsync(Path.Combine(ProcDir, "net", "dev"));
            Dictionary<string, AppNetworkStatsModel> networkStats = [with(StringComparer.Ordinal)];

            for (int i = 2; i < lines.Length; i++)
            {
                string[] parts = lines[i].Split([' ', ':'], StringSplitOptions.RemoveEmptyEntries);

                if (parts.Length >= 10)
                {
                    string networkName = parts[0];
                    long rxBytes = long.Parse(parts[1], CultureInfo.InvariantCulture);
                    long txBytes = long.Parse(parts[9], CultureInfo.InvariantCulture);

                    networkStats.Add(networkName, new(rxBytes, txBytes));
                }
            }

            return networkStats;
        }

        Dictionary<string, AppNetworkStatsModel> prevNetworkStats = await ReadNetworkStatsAsync();
        await Task.Delay(DelayInMs);
        Dictionary<string, AppNetworkStatsModel> currNetworkStats = await ReadNetworkStatsAsync();

        Dictionary<string, AppNetworkSpeedModel> networkSpeeds = new(prevNetworkStats.Count, StringComparer.Ordinal);
        foreach (KeyValuePair<string, AppNetworkStatsModel> kvp in prevNetworkStats)
        {
            string networkName = kvp.Key;
            double rxSpeedKbits = (currNetworkStats[networkName].Received - kvp.Value.Received) * 8.0 / BytesPerKbit / (DelayInMs / 1000.0);
            double txSpeedKbits = (currNetworkStats[networkName].Transmitted - kvp.Value.Transmitted) * 8.0 / BytesPerKbit / (DelayInMs / 1000.0);

            networkSpeeds.Add(networkName, new(Math.Round(rxSpeedKbits, 2, MidpointRounding.ToEven), Math.Round(txSpeedKbits, 2, MidpointRounding.ToEven)));
        }

        return networkSpeeds;
    }

    public static string GetSystemOs
        => RuntimeInformation.OSDescription;

    public static string GetSystemOsArch
        => RuntimeInformation.OSArchitecture.ToString();

    public static DateTimeOffset GetSystemUptime
        => DateTimeOffset.Now.AddMilliseconds(-Environment.TickCount64);
}
