using System;
using System.ComponentModel.DataAnnotations;
using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Settings;

internal sealed record class DiscordStatusSettings
{
    /// <summary>
    /// The activity type the bot is showing.
    /// </summary>
    [Range(0, 5, ErrorMessage = "The Activity number is out of range. Please choose one between 0 and 5.")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingDefault)]
    public int Activity { get; set; } = 2;

    /// <summary>
    /// What the bot is doing.
    /// </summary>
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingDefault)]
    public string Doing { get; set; } = "Music";

    /// <summary>
    /// The status the bot is showing.
    /// </summary>
    [Range(0, 5, ErrorMessage = "The Status number is out of range. Please choose one between 0 and 5.")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingDefault)]
    public int Status { get; set; } = 1;

    /// <summary>
    /// The stream url if the activity is set to streaming.
    /// </summary>
    [Url(ErrorMessage = "Your StreamUrl is no real Url!")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingDefault)]
    public Uri? StreamUrl { get; set; }
}
