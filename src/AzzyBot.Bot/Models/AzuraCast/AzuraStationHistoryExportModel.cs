using System;

using Dameng.SepEx;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the custom data for a song that was played on the station to export it.
/// </summary>
[GenSepParsable]
public sealed partial record class AzuraStationHistoryExportModel
{
    /// <summary>
    /// The date the song was played.
    /// </summary>
    public string Date { get; init; } = string.Empty;

    /// <summary>
    /// The time the song was played.
    /// </summary>
    public DateTimeOffset PlayedAt { get; set; }

    /// <summary>
    /// The song artist.
    /// </summary>
    public required string Artist { get; set; }

    /// <summary>
    /// The song title.
    /// </summary>
    public required string Title { get; set; }

    /// <summary>
    /// The song album.
    /// </summary>
    public string Album { get; set; } = string.Empty;

    /// <summary>
    /// The song duration in seconds.
    /// </summary>
    public required int Length { get; set; }

    /// <summary>
    /// Indicates whether the song is a listener request.
    /// </summary>
    public bool SongRequest { get; set; }

    /// <summary>
    /// The streamer that was connected when the song was played.
    /// </summary>
    public string Streamer { get; set; } = string.Empty;

    /// <summary>
    /// Indicates the playlist that the song was played from, if available, or empty string if not.
    /// </summary>
    public string Playlist { get; set; } = string.Empty;
}
