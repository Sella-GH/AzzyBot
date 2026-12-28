using System.Collections.Generic;
using System.Linq;
using System.Reflection;

using AzzyBot.Bot.Commands.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.Trees;

namespace AzzyBot.Bot.Tests.Commands;

internal static class CommandTree
{
    /// <summary>
    /// Reads every command of the bot as DSharpPlus builds it, with the checks of its groups.
    /// </summary>
    public static IEnumerable<Command> ReadCommands()
    {
        return typeof(ConfigGroup).Assembly.GetTypes()
            .Where(static t => !t.IsNested && t.IsDefined(typeof(CommandAttribute)))
            .SelectMany(static t => CommandBuilder.From(t).Build().Flatten())
            .Where(static c => c.Method is not null);
    }
}
