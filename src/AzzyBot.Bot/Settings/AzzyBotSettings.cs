using System;
using System.ComponentModel.DataAnnotations;
using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Settings;

public sealed record class AzzyBotSettings
{
    /// <summary>
    /// The discord bot token.
    /// </summary>
    [Required(ErrorMessage = "The bot token is the important part of running the bot and cannot be missing.")]
    public required string BotToken { get; set; }

    /// <summary>
    /// The main server id where the bot is running.
    /// </summary>
    [Required]
    [Range(ulong.MinValue, ulong.MaxValue, ErrorMessage = "A server id can only contain numbers!")]
    public required ulong ServerId { get; set; }

    /// <summary>
    /// The error channel id where the bot will send error messages.
    /// </summary>
    [Required]
    [Range(ulong.MinValue, ulong.MaxValue, ErrorMessage = "A channel id can only contain numbers!")]
    public required ulong ErrorChannelId { get; set; }

    /// <summary>
    /// The notification channel id where the bot will send notifications.
    /// </summary>
    [Required]
    [Range(ulong.MinValue, ulong.MaxValue, ErrorMessage = "A channel id can only contain numbers!")]
    public required ulong NotificationChannelId { get; set; }

    /// <summary>
    /// The announcement channel id where the bot will send its announcements.
    /// </summary>
    [Range(ulong.MinValue, ulong.MaxValue, ErrorMessage = "A channel id can only contain numbers!")]
    public ulong BotAnnouncementChannelId { get; set; }

    /// <summary>
    /// The settings file when it gets updated.
    /// </summary>
    [JsonIgnore(Condition = JsonIgnoreCondition.Always)]
    public string? SettingsFile { get; set; }

    /// <summary>
    /// Whether the bot runs inside a container.
    /// </summary>
    [JsonIgnore(Condition = JsonIgnoreCondition.Always)]
    public bool IsRunningInContainer { get; set; }
}
