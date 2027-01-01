using System;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Core.Constants;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// Answers a command with a file, or says that the file is too big for Discord.
/// </summary>
internal static class FileAnswer
{
    /// <summary>
    /// Sends the message with the file, and deletes the file afterwards.
    /// </summary>
    /// <param name="context">The command, whose answer was promised before.</param>
    /// <param name="content">The text beside the file.</param>
    /// <param name="path">The file, which has to be a temporary one.</param>
    /// <param name="name">The name that Discord shows.</param>
    public static Task SendAsync(SlashCommandContext context, string content, string path, string name)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentException.ThrowIfNullOrWhiteSpace(content);
        ArgumentException.ThrowIfNullOrWhiteSpace(path);
        ArgumentException.ThrowIfNullOrWhiteSpace(name);

        return SendCoreAsync(context, content, path, name);
    }

    private static async Task SendCoreAsync(SlashCommandContext context, string content, string path, string name)
    {
        await using MessageAttachments file = new(path, name);
        DiscordMessageBuilder builder = new();
        bool isAttached = file.AttachTo(builder, FileSizeConstants.DiscordFileSize);
        builder.WithContent((isAttached) ? content : GeneralTextConstants.FileTooBigForDiscord);

        await context.EditResponseAsync(builder);
    }
}
