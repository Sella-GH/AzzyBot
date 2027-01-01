using System;
using System.Globalization;
using System.Linq;
using System.Text.Json.Nodes;

namespace AzzyBot.Bot.IntegrationTests.Discord;

/// <summary>
/// Builds the event of a slash command from the command that the bot registered, so that a call with a wrong name or option fails as it does in Discord.
/// </summary>
internal static class InteractionFactory
{
    private const int SlashCommandType = 1;
    private const int CommandInteractionType = 2;
    private const int ClickInteractionType = 3;
    private const int SuggestionInteractionType = 4;
    private const int ButtonType = 2;
    private const int ChannelOptionType = 7;
    private const int RoleOptionType = 8;
    private const int AttachmentOptionType = 11;

    public static JsonObject Create(SlashCommandCall call, JsonObject command, string id, string attachmentId)
    {
        string[] names = call.Name.Split(' ');
        JsonObject resolved = [];
        JsonObject data = new()
        {
            ["id"] = command["id"]!.DeepClone(),
            ["name"] = names[0],
            ["type"] = SlashCommandType,
            ["options"] = CreateOptions(call, command, names.AsSpan(1), attachmentId, resolved),
            ["resolved"] = resolved
        };

        int type = (call.TypedOption is null) ? CommandInteractionType : SuggestionInteractionType;

        return CreateEvent(call, type, call.UserId, data, id);
    }

    /// <summary>
    /// Builds the event of a click on the first button of a message.
    /// </summary>
    public static JsonObject CreateClick(SlashCommandCall call, JsonObject message, ulong userId, string id)
    {
        JsonObject data = new()
        {
            ["custom_id"] = message["components"]![0]!["components"]![0]!["custom_id"]!.DeepClone(),
            ["component_type"] = ButtonType
        };

        JsonObject click = CreateEvent(call, ClickInteractionType, userId, data, id);
        click["message"] = message.DeepClone();

        return click;
    }

    private static JsonObject CreateEvent(SlashCommandCall call, int type, ulong userId, JsonObject data, string id)
        => new()
        {
            ["id"] = id,
            ["application_id"] = FakeServer.ToText(FakeServer.BotId),
            ["type"] = type,
            ["token"] = id,
            ["version"] = 1,
            ["guild_id"] = FakeServer.ToText(call.ServerId),
            ["channel_id"] = FakeServer.ToText(call.ChannelId),
            ["channel"] = FakeServer.CreateChannel(call.ChannelId, call.ServerId),
            ["member"] = FakeServer.CreateMember(userId),
            ["locale"] = "en-GB",
            ["guild_locale"] = "en-GB",
            ["app_permissions"] = call.BotPermissions.ToString(),
            ["entitlements"] = new JsonArray(),
            ["context"] = 0,
            ["data"] = data
        };

    private static JsonArray CreateOptions(SlashCommandCall call, JsonObject parent, ReadOnlySpan<string> names, string attachmentId, JsonObject resolved)
    {
        if (names.IsEmpty)
            return CreateValues(call, parent, attachmentId, resolved);

        JsonObject child = FindOption(parent, names[0]);
        JsonObject group = new()
        {
            ["name"] = names[0],
            ["type"] = child["type"]!.DeepClone(),
            ["options"] = CreateOptions(call, child, names[1..], attachmentId, resolved)
        };

        return [group];
    }

    private static JsonArray CreateValues(SlashCommandCall call, JsonObject command, string attachmentId, JsonObject resolved)
    {
        JsonArray values = [];
        foreach ((string name, JsonNode value) in call.Options)
        {
            JsonObject definition = FindOption(command, name);
            int type = (int)definition["type"]!;
            if (type is ChannelOptionType)
                RequireOfferedChannel(definition, value);

            JsonObject option = new() { ["name"] = name, ["type"] = type, ["value"] = value.DeepClone() };
            if (string.Equals(name, call.TypedOption, StringComparison.Ordinal))
                option["focused"] = true;

            values.Add(option);
            Resolve(type, $"{value}", call.ServerId, resolved);
        }

        if (call.Attachment is not null)
        {
            JsonObject definition = Options(command).First(static option => (int)option["type"]! is AttachmentOptionType);
            JsonObject option = new() { ["name"] = definition["name"]!.DeepClone(), ["type"] = definition["type"]!.DeepClone(), ["value"] = attachmentId };
            values.Add(option);
            resolved["attachments"] = new JsonObject() { [attachmentId] = CreateAttachment(call.Attachment, attachmentId) };
        }

        string[] missing = [.. Options(command)
            .Where(static option => (bool?)option["required"] is true)
            .Select(static option => $"{option["name"]}")
            .Except(values.Select(static value => $"{value!["name"]}"), StringComparer.Ordinal)];

        return (missing.Length is 0 || call.TypedOption is not null)
            ? values
            : throw new ArgumentException($"Discord sends no command without its required options: {string.Join(", ", missing)}.", nameof(call));
    }

    /// <summary>
    /// Fails when Discord does not offer the channel, because the option names other types.
    /// </summary>
    /// <exception cref="ArgumentException">The option takes no channel of this type.</exception>
    private static void RequireOfferedChannel(JsonObject definition, JsonNode value)
    {
        int type = (int)FakeServer.CreateChannel(ulong.Parse($"{value}", CultureInfo.InvariantCulture))["type"]!;
        JsonArray types = definition["channel_types"]?.AsArray() ?? [];
        if (types.Count is not 0 && !types.Any(offered => (int)offered! == type))
            throw new ArgumentException($"Discord offers no channel of the type {type.ToString(CultureInfo.InvariantCulture)} for the option {definition["name"]}.", nameof(value));
    }

    /// <summary>
    /// Adds the object behind a number, because an option holds only the number of a channel or a role.
    /// </summary>
    private static void Resolve(int type, string value, ulong serverId, JsonObject resolved)
    {
        switch (type)
        {
            case ChannelOptionType:
                AddResolved(resolved, "channels", value, FakeServer.CreateChannel(ulong.Parse(value, CultureInfo.InvariantCulture), serverId));
                break;

            case RoleOptionType:
                AddResolved(resolved, "roles", value, FakeServer.CreateRole(ulong.Parse(value, CultureInfo.InvariantCulture)));
                break;

            default:
                break;
        }
    }

    private static void AddResolved(JsonObject resolved, string kind, string id, JsonObject value)
    {
        JsonObject values = resolved[kind]?.AsObject() ?? [];
        resolved[kind] = values;
        values[id] = value;
    }

    private static JsonObject CreateAttachment(FakeAttachment attachment, string id)
        => new()
        {
            ["id"] = id,
            ["filename"] = attachment.FileName,
            ["size"] = attachment.Content.Length,
            ["url"] = attachment.Address.AbsoluteUri,
            ["proxy_url"] = attachment.Address.AbsoluteUri,
            ["content_type"] = "audio/mpeg"
        };

    private static JsonObject FindOption(JsonObject parent, string name)
        => Options(parent).FirstOrDefault(option => string.Equals($"{option["name"]}", name, StringComparison.Ordinal))
            ?? throw new ArgumentException($"The bot registered no command or option {name} below {parent["name"]}.", nameof(name));

    private static JsonObject[] Options(JsonObject parent)
        => [.. (parent["options"]?.AsArray() ?? []).Select(static option => option!.AsObject())];
}
