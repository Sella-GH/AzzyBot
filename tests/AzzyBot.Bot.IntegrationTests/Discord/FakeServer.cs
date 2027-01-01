using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.Json.Nodes;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.IntegrationTests.Discord;

/// <summary>
/// The Discord servers, with their channels, roles and members in the form in which Discord sends them.
/// </summary>
/// <remarks>
/// Every server has the same channels, roles and members, and only its own number differs.
/// </remarks>
internal static class FakeServer
{
    public const ulong BotId = 1001;
    public const ulong OwnerId = 1002;
    public const ulong ListenerId = 1003;

    /// <summary>
    /// A member who may attach files on the server, but not in the upload channel.
    /// </summary>
    public const ulong MutedListenerId = 1004;
    public const ulong StationAdminId = 1005;
    public const ulong DjId = 1006;

    /// <summary>
    /// The owner of another server, who takes no messages from the bot.
    /// </summary>
    public const ulong ClosedOwnerId = 1007;
    public const string ClosedOwner = "1007";

    /// <summary>
    /// The home server of the bot, and also its role that every member has.
    /// </summary>
    public const ulong ServerId = 2001;
    public const ulong AdminRoleId = 2002;
    public const ulong StationAdminRoleId = 2003;
    public const ulong DjRoleId = 2004;
    public const ulong GeneralChannelId = 3001;
    public const ulong UploadChannelId = 3002;
    public const ulong NotificationChannelId = 3003;
    public const ulong ErrorChannelId = 3004;

    /// <summary>
    /// A channel that holds posts and no messages.
    /// </summary>
    public const ulong ForumChannelId = 3005;

    /// <summary>
    /// A voice channel in which the bot may speak, but which it may not join without the role of the admins.
    /// </summary>
    public const ulong VoiceChannelId = 3006;

    /// <summary>
    /// A channel for which Discord refuses every message of the bot.
    /// </summary>
    public const ulong ClosedChannelId = 3007;
    public const string ClosedChannel = "3007";
    private const string ServerName = "Trial server";
    private const int TextChannelType = 0;
    private const int VoiceChannelType = 2;
    private const int ForumChannelType = 15;
    private const int MemberOverwriteType = 1;
    private const string JoinedAt = "2026-01-01T00:00:00.000000+00:00";

    public static string ToText(ulong id)
        => id.ToString(CultureInfo.InvariantCulture);

    public static JsonObject CreateUser(ulong id)
        => new()
        {
            ["id"] = ToText(id),
            ["username"] = NameOf(id),
            ["global_name"] = NameOf(id),
            ["discriminator"] = "0",
            ["avatar"] = null,
            ["bot"] = id is BotId,
            ["flags"] = 0
        };

    public static JsonObject CreateMember(ulong id)
        => new()
        {
            ["user"] = CreateUser(id),
            ["roles"] = new JsonArray([.. RolesOf(id).Select(static role => JsonValue.Create(ToText(role)))]),
            ["joined_at"] = JoinedAt,
            ["deaf"] = false,
            ["mute"] = false,
            ["flags"] = 0
        };

    public static JsonObject CreateChannel(ulong id, ulong serverId = ServerId)
    {
        JsonArray overwrites = id switch
        {
            UploadChannelId => [CreateOverwrite(MutedListenerId, allowed: [], denied: [DiscordPermission.AttachFiles])],
            VoiceChannelId => [CreateOverwrite(BotId, allowed: [DiscordPermission.Speak], denied: [DiscordPermission.Connect])],
            _ => []
        };

        return new()
        {
            ["id"] = ToText(id),
            ["guild_id"] = ToText(serverId),
            ["type"] = id switch
            {
                ForumChannelId => ForumChannelType,
                VoiceChannelId => VoiceChannelType,
                _ => TextChannelType
            },
            ["name"] = $"channel-{ToText(id)}",
            ["position"] = 0,
            ["permission_overwrites"] = overwrites,
            ["nsfw"] = false
        };
    }

    /// <summary>
    /// Creates the short form that a list of servers has.
    /// </summary>
    public static JsonObject CreateSummary()
        => new()
        {
            ["id"] = ToText(ServerId),
            ["name"] = ServerName,
            ["owner"] = false,
            ["permissions"] = CreatePermissions(DiscordPermission.Administrator),
            ["features"] = new JsonArray()
        };

    public static JsonObject CreateServer(ulong serverId = ServerId)
        => new()
        {
            ["id"] = ToText(serverId),
            ["name"] = ServerName,
            ["owner_id"] = ToText(OwnerId),
            ["joined_at"] = JoinedAt,
            ["member_count"] = 6,
            ["premium_tier"] = 0,
            ["roles"] = CreateRoles(serverId),
            ["channels"] = new JsonArray(CreateChannel(GeneralChannelId, serverId), CreateChannel(UploadChannelId, serverId), CreateChannel(NotificationChannelId, serverId), CreateChannel(ErrorChannelId, serverId)),
            ["members"] = new JsonArray(CreateMember(BotId), CreateMember(OwnerId), CreateMember(ListenerId), CreateMember(MutedListenerId), CreateMember(StationAdminId), CreateMember(DjId)),
            ["presences"] = new JsonArray(),
            ["threads"] = new JsonArray(),
            ["emojis"] = new JsonArray(),
            ["stickers"] = new JsonArray(),
            ["voice_states"] = new JsonArray(),
            ["stage_instances"] = new JsonArray(),
            ["guild_scheduled_events"] = new JsonArray(),
            ["features"] = new JsonArray()
        };

    public static JsonArray CreateRoles(ulong serverId)
        => [CreateRole(serverId), CreateRole(AdminRoleId), CreateRole(StationAdminRoleId), CreateRole(DjRoleId)];

    public static JsonObject CreateServerWithClosedOwner(ulong serverId)
    {
        JsonObject server = CreateServer(serverId);
        server["owner_id"] = ClosedOwner;
        server["members"]!.AsArray().Add(CreateMember(ClosedOwnerId));

        return server;
    }

    /// <summary>
    /// Creates a server on which the bot has no role, and a listener who is in the voice channel.
    /// </summary>
    public static JsonObject CreateServerWithVoice(ulong serverId)
    {
        JsonObject server = CreateServer(serverId);
        server["channels"]!.AsArray().Add(CreateChannel(VoiceChannelId, serverId));
        server["members"]![0]!["roles"] = new JsonArray();
        JsonObject voiceState = new()
        {
            ["channel_id"] = ToText(VoiceChannelId),
            ["user_id"] = ToText(ListenerId),
            ["session_id"] = "trial",
            ["deaf"] = false,
            ["mute"] = false,
            ["self_deaf"] = false,
            ["self_mute"] = false,
            ["self_video"] = false,
            ["suppress"] = false
        };
        server["voice_states"] = new JsonArray(voiceState);

        return server;
    }

    private static JsonObject CreateOverwrite(ulong memberId, DiscordPermission[] allowed, DiscordPermission[] denied)
        => new()
        {
            ["id"] = ToText(memberId),
            ["type"] = MemberOverwriteType,
            ["allow"] = CreatePermissions(allowed),
            ["deny"] = CreatePermissions(denied)
        };

    public static JsonObject CreateRole(ulong id)
        => new()
        {
            ["id"] = ToText(id),
            ["name"] = $"role-{ToText(id)}",
            ["permissions"] = CreatePermissions(PermissionsOf(id)),
            ["position"] = 0,
            ["hoist"] = false,
            ["managed"] = false,
            ["mentionable"] = false,
            ["flags"] = 0
        };

    private static string CreatePermissions(params DiscordPermission[] permissions)
        => new DiscordPermissions(permissions).ToString();

    private static string NameOf(ulong id)
        => id switch
        {
            BotId => "azzybot",
            OwnerId => "owner",
            ListenerId => "listener",
            MutedListenerId => "muted-listener",
            StationAdminId => "station-admin",
            DjId => "dj",
            ClosedOwnerId => "closed-owner",
            _ => throw new ArgumentOutOfRangeException(nameof(id), id, "The server has no such member.")
        };

    private static IReadOnlyList<ulong> RolesOf(ulong id)
        => id switch
        {
            BotId or OwnerId => [AdminRoleId],
            StationAdminId => [StationAdminRoleId],
            DjId => [DjRoleId],
            _ => []
        };

    /// <summary>
    /// Returns the permissions of a role, where every other number is a server and so its role for everyone.
    /// </summary>
    private static DiscordPermission[] PermissionsOf(ulong roleId)
        => roleId switch
        {
            AdminRoleId => [DiscordPermission.Administrator],
            StationAdminRoleId or DjRoleId => [],
            _ => [DiscordPermission.ViewChannel, DiscordPermission.UseApplicationCommands, DiscordPermission.AttachFiles]
        };
}
