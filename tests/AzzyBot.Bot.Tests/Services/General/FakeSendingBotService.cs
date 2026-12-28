using System;
using System.Collections.Generic;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.Discord;

namespace AzzyBot.Bot.Tests.Services.General;

/// <summary>
/// Stands in for the service of the Discord bot and keeps the text of each message that it is asked to send to a channel.
/// </summary>
public class FakeSendingBotService : DispatchProxy
{
    public IList<string> Messages { get; } = [];

    protected override object? Invoke(MethodInfo? targetMethod, object?[]? args)
    {
        if (targetMethod?.Name is not nameof(IDiscordBotService.SendMessageAsync))
            throw new NotSupportedException(targetMethod?.Name);

        Messages.Add($"{args?[1]}");

        return Task.FromResult(true);
    }
}
