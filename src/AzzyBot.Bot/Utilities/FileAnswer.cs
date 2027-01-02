using System;
using System.IO;
using System.Threading.Tasks;

using AzzyBot.Bot.Helpers;
using AzzyBot.Core.Helpers;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;

namespace AzzyBot.Bot.Utilities;

/// <summary>
/// Answers a command with a file, or says that the file is too big for Discord.
/// </summary>
public static class FileAnswer
{
    /// <summary>
    /// Sends the message with the file, which stays on the disk.
    /// </summary>
    /// <param name="context">The command, whose answer was promised before.</param>
    /// <param name="content">The text beside the file.</param>
    /// <param name="path">The file.</param>
    /// <param name="name">The name that Discord shows.</param>
    public static async Task SendAsync(SlashCommandContext context, string content, string path, string name)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentException.ThrowIfNullOrWhiteSpace(content);
        ArgumentException.ThrowIfNullOrWhiteSpace(path);
        ArgumentException.ThrowIfNullOrWhiteSpace(name);

        // The bot still writes to its newest log while it sends it
        await using FileStream stream = new(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
        if (stream.Length > FileSizes.DiscordFileSize)
        {
            await context.EditResponseAsync(GeneralStrings.FileTooBigForDiscord);
            return;
        }

        DiscordMessageBuilder builder = new();
        builder.WithContent(content).AddFile(name, stream);
        await context.EditResponseAsync(builder);
    }
}
