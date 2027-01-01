using System;
using System.Collections.Generic;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Core.Constants;
using AzzyBot.Data.Entities;

namespace AzzyBot.Bot.Services.AzuraCast;

/// <summary>
/// Reads the names of the stored stations, which only AzuraCast knows.
/// </summary>
internal static class AzuraCastStationNames
{
    /// <summary>
    /// Returns a name for every station of the instance by its database id. A station whose name cannot be read has its number as its name.
    /// </summary>
    /// <param name="azuraCast">The instance with its preferences, its stations and its guild.</param>
    /// <param name="azuraCastApi">Asks AzuraCast for the names.</param>
    /// <param name="cronJobManager">Starts a check of the instance when a request failed.</param>
    /// <param name="botService">Reports a missing permission or station to the notification channel.</param>
    /// <param name="cancellationToken">Stops the requests.</param>
    public static Task<IReadOnlyDictionary<int, string>> ReadAsync(AzuraCastEntity azuraCast, IAzuraCastApiService azuraCastApi, ICronJobManager cronJobManager, IDiscordBotService botService, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(azuraCast);
        ArgumentNullException.ThrowIfNull(azuraCastApi);
        ArgumentNullException.ThrowIfNull(cronJobManager);
        ArgumentNullException.ThrowIfNull(botService);

        return ReadCoreAsync(azuraCast, azuraCastApi, cronJobManager, botService, cancellationToken);
    }

    private static async Task<IReadOnlyDictionary<int, string>> ReadCoreAsync(AzuraCastEntity azuraCast, IAzuraCastApiService azuraCastApi, ICronJobManager cronJobManager, IDiscordBotService botService, CancellationToken cancellationToken)
    {
        Dictionary<int, string> names = [with(azuraCast.Stations.Count)];
        bool isReachable = azuraCast.IsOnline;
        bool hasFailed = false;
        foreach (AzuraCastStationEntity station in azuraCast.Stations)
        {
            string? name = null;
            if (isReachable)
            {
                try
                {
                    name = await ReadNameAsync(azuraCast, station, azuraCastApi, botService, cancellationToken);
                }
                catch (HttpRequestException exception)
                {
                    // Without any answer the other stations are not asked, because each request would wait for its time limit.
                    isReachable = exception.StatusCode is not null;
                    hasFailed = true;
                }
                catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
                {
                    isReachable = false;
                    hasFailed = true;
                }
            }

            names.Add(station.Id, name ?? string.Create(CultureConstants.UserText, $"Station {station.StationId}"));
        }

        if (hasFailed)
            cronJobManager.RunAzuraStatusPingJob(azuraCast);

        return names;
    }

    private static async Task<string?> ReadNameAsync(AzuraCastEntity azuraCast, AzuraCastStationEntity station, IAzuraCastApiService azuraCastApi, IDiscordBotService botService, CancellationToken cancellationToken)
    {
        AzuraStation? azuraStation = null;
        string refusal = string.Create(CultureConstants.UserText, $"I don't have the permission to access the **station** ({station.StationId}) endpoint.\n{azuraCastApi.AzuraCastPermissionsGuide}");
        try
        {
            (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, station);

            azuraStation = await azuraCastApi.GetStationAsync(baseUrl, apiKey, station.StationId, cancellationToken);
        }
        catch (AzuraCastRequestException exception)
        {
            refusal = exception.DescribeForUser();
        }
        catch (InvalidOperationException)
        {
            // This can happen when the permissions are not sufficient to access the station.
            refusal = string.Create(CultureConstants.UserText, $"I can't access the **station** ({station.StationId}) endpoint.\n{azuraCastApi.AzuraCastPermissionsGuide} Maybe also check if the API key is valid.");
        }

        if (azuraStation is null)
            await botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, refusal);

        return azuraStation?.Name;
    }
}
