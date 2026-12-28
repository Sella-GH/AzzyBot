using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Threading.Tasks;

using DSharpPlus.Commands;
using DSharpPlus.Commands.Trees;
using DSharpPlus.Entities;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

/// <summary>
/// A context of a command that keeps the texts it was answered with, and sends nothing.
/// </summary>
public sealed record class FakeCommandContext : CommandContext
{
    [SetsRequiredMembers]
    [SuppressMessage("Design", "MA0191:Do not use the null-forgiving operator", Justification = "Each of these members needs a connection to Discord, and a lookup reads none (2026-12-28).")]
    public FakeCommandContext()
    {
        User = null!;
        Channel = null!;
        Extension = null!;
        Command = null!;
        ServiceScope = null!;
        Arguments = new Dictionary<CommandParameter, object?>();
    }

    public IList<string> Answers { get; } = [];

    public override ValueTask<DiscordMessage> EditResponseAsync(string content)
    {
        Answers.Add(content);

        return default;
    }

    public override ValueTask<DiscordMessage> EditResponseAsync(IDiscordMessageBuilder builder)
        => default;

    public override ValueTask RespondAsync(IDiscordMessageBuilder builder)
        => default;

    public override ValueTask DeferResponseAsync()
        => default;

    public override ValueTask DeleteResponseAsync()
        => default;

    public override ValueTask<DiscordMessage?> GetResponseAsync()
        => default;

    public override ValueTask<DiscordMessage> FollowupAsync(IDiscordMessageBuilder builder)
        => default;

    public override ValueTask<DiscordMessage> EditFollowupAsync(ulong messageId, IDiscordMessageBuilder builder)
        => default;

    public override ValueTask<DiscordMessage?> GetFollowupAsync(ulong messageId, bool ignoreCache = false)
        => default;

    public override ValueTask DeleteFollowupAsync(ulong messageId)
        => default;
}
