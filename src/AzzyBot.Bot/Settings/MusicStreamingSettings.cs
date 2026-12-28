using System;
using System.ComponentModel.DataAnnotations;
using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Settings;

internal sealed record class MusicStreamingSettings
{
    /// <summary>
    /// The hostname of the lavalink server.
    /// </summary>
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? LavalinkHost { get; set; } = "AzzyBot-Ms";

    /// <summary>
    /// The port of the lavalink server.
    /// </summary>
    [Range(0, ushort.MaxValue, ErrorMessage = "The LavalinkPort number is out of range. Please choose one between 0 and 65535.")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingDefault)]
    public int LavalinkPort { get; set; } = 2333;

    /// <summary>
    /// Whether the bot connects to the lavalink server with TLS, over HTTPS.
    /// </summary>
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingDefault)]
    public bool LavalinkUseTls { get; set; }

    /// <summary>
    /// The password of the lavalink server.
    /// </summary>
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? LavalinkPassword { get; set; } = "AzzyB0TMus1cStr3am!ng";
}
