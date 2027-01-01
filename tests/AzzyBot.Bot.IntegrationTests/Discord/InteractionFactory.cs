using System;
using System.Linq;
using System.Text.Json.Nodes;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.IntegrationTests.Discord;

/// <summary>
/// Builds the event of a slash command from the command that the bot registered, so that a call with a wrong name or option fails as it does in Discord.
/// </summary>
internal static class InteractionFactory
{
    private const int SlashCommandType = 1;
    private const int CommandInteractionType = 2;
    private const int AttachmentOptionType = 11;

    public static JsonObject Create(SlashCommandCall call, JsonObject command, string id, string attachmentId)
    {
        string[] names = call.Name.Split(' ');
        JsonObject data = new()
        {
            ["id"] = command["id"]!.DeepClone(),
            ["name"] = names[0],
            ["type"] = SlashCommandType,
            ["options"] = CreateOptions(call, command, names.AsSpan(1), attachmentId)
        };

        if (call.Attachment is not null)
            data["resolved"] = new JsonObject() { ["attachments"] = new JsonObject() { [attachmentId] = CreateAttachment(call.Attachment, attachmentId) } };

        return new()
        {
            ["id"] = id,
            ["application_id"] = FakeServer.ToText(FakeServer.BotId),
            ["type"] = CommandInteractionType,
            ["token"] = id,
            ["version"] = 1,
            ["guild_id"] = FakeServer.ToText(FakeServer.ServerId),
            ["channel_id"] = FakeServer.ToText(call.ChannelId),
            ["channel"] = FakeServer.CreateChannel(call.ChannelId),
            ["member"] = FakeServer.CreateMember(call.UserId),
            ["locale"] = "en-GB",
            ["guild_locale"] = "en-GB",
            ["app_permissions"] = DiscordPermissions.All.ToString(),
            ["entitlements"] = new JsonArray(),
            ["context"] = 0,
            ["data"] = data
        };
    }

    private static JsonArray CreateOptions(SlashCommandCall call, JsonObject parent, ReadOnlySpan<string> names, string attachmentId)
    {
        if (names.IsEmpty)
            return CreateValues(call, parent, attachmentId);

        JsonObject child = FindOption(parent, names[0]);
        JsonObject group = new()
        {
            ["name"] = names[0],
            ["type"] = child["type"]!.DeepClone(),
            ["options"] = CreateOptions(call, child, names[1..], attachmentId)
        };

        return [group];
    }

    private static JsonArray CreateValues(SlashCommandCall call, JsonObject command, string attachmentId)
    {
        JsonArray values = [];
        foreach ((string name, JsonNode value) in call.Options)
        {
            JsonObject option = new() { ["name"] = name, ["type"] = FindOption(command, name)["type"]!.DeepClone(), ["value"] = value.DeepClone() };
            values.Add(option);
        }

        if (call.Attachment is not null)
        {
            JsonObject definition = Options(command).First(static option => (int)option["type"]! is AttachmentOptionType);
            JsonObject option = new() { ["name"] = definition["name"]!.DeepClone(), ["type"] = definition["type"]!.DeepClone(), ["value"] = attachmentId };
            values.Add(option);
        }

        string[] missing = [.. Options(command)
            .Where(static option => (bool?)option["required"] is true)
            .Select(static option => $"{option["name"]}")
            .Except(values.Select(static value => $"{value!["name"]}"), StringComparer.Ordinal)];

        return (missing.Length is 0)
            ? values
            : throw new ArgumentException($"Discord sends no command without its required options: {string.Join(", ", missing)}.", nameof(call));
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
