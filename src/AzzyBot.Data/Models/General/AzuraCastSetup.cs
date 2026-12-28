using System;

namespace AzzyBot.Data.Models.General;

/// <summary>
/// The settings of a new AzuraCast instance.
/// It is no record, because the text of a record would show the key.
/// </summary>
public sealed class AzuraCastSetup
{
    public required Uri BaseUrl { get; init; }
    public required string ApiKey { get; init; }
    public required ulong InstanceAdminGroup { get; init; }
    public required ulong NotificationId { get; init; }
    public required ulong OutagesId { get; init; }
    public required bool ServerStatus { get; init; }
    public required bool Updates { get; init; }
    public required bool Changelog { get; init; }
}
