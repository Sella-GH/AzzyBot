using System;
using System.Collections.Generic;
using System.ComponentModel.DataAnnotations;
using System.Text.Json.Serialization;

using AzzyBot.Bot.Settings.Validators;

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
    [Range(1d, ulong.MaxValue, ErrorMessage = "The ServerId has to be the id of your home server and cannot be 0.")]
    public required ulong ServerId { get; set; }

    /// <summary>
    /// The error channel id where the bot will send error messages.
    /// </summary>
    /// <remarks>
    /// 0 does not switch the reports off: an error still reaches the log, but sending its report then fails.
    /// </remarks>
    [Required]
    [Range(ulong.MinValue, ulong.MaxValue, ErrorMessage = "A channel id can only contain numbers!")]
    public required ulong ErrorChannelId { get; set; }

    /// <summary>
    /// The notification channel id where the bot will send notifications.
    /// </summary>
    /// <remarks>
    /// With 0, a notice about a new version goes to the system channel of the home server and a refused private address only reaches the log.
    /// The notices about servers that add or remove the bot cannot be sent then, and the attempt ends in an error.
    /// </remarks>
    [Required]
    [Range(ulong.MinValue, ulong.MaxValue, ErrorMessage = "A channel id can only contain numbers!")]
    public required ulong NotificationChannelId { get; set; }

    /// <summary>
    /// The announcement channel id where the bot will send its announcements.
    /// </summary>
    /// <remarks>
    /// With 0, a message to all servers goes to no announcement channel.
    /// </remarks>
    [Range(ulong.MinValue, ulong.MaxValue, ErrorMessage = "A channel id can only contain numbers!")]
    public ulong BotAnnouncementChannelId { get; set; }

    /// <summary>
    /// The host names and IP addresses to which the bot may connect although their address is not public.
    /// </summary>
    /// <remarks>
    /// The bot looks only at the address to which the name of an AzuraCast instance resolves.
    /// An instance with a public address needs no entry, also when it runs on the same machine as the bot.
    /// An entry is needed for a private address, the name of a container and a name that resolves to a private address.
    /// A listed name counts only for this name and not for its address, and a listed address counts for every name that resolves to it.
    /// List a name only if you control its DNS, otherwise list the IP address: whoever controls the DNS can point the name at any address in the network of the bot.
    /// Every administrator of a server with the bot can then enter this host as an AzuraCast instance, with every port.
    /// When the environment sets a proxy, the bot connects only to the proxy, so it checks the address of the proxy and not the one of the instance.
    /// The proxy then has to refuse private addresses itself.
    /// </remarks>
    [HostList]
    public IReadOnlyList<string> AllowedPrivateHosts { get; set; } = [];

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
