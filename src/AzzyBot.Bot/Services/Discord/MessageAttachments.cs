using System;
using System.Collections.Generic;
using System.IO;
using System.Threading.Tasks;

using AzzyBot.Core.Utilities.General;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// The files of one message. Disposing closes them and deletes every one, the ones that were not attached too.
/// </summary>
internal sealed class MessageAttachments(IReadOnlyList<string> paths) : IAsyncDisposable
{
    private readonly IReadOnlyList<string> _paths = paths;
    private readonly List<FileStream> _streams = [];

    /// <summary>
    /// Attaches the files in their order under their names, as long as all of them together stay within the limit.
    /// </summary>
    /// <param name="builder">The message.</param>
    /// <param name="sizeLimit">The most bytes that the files of the message may have together.</param>
    public void AttachTo(DiscordMessageBuilder builder, long sizeLimit)
    {
        ArgumentNullException.ThrowIfNull(builder);

        long size = 0;
        foreach (string path in _paths)
        {
            size += new FileInfo(path).Length;
            if (size > sizeLimit)
                break;

            FileStream stream = new(path, FileMode.Open, FileAccess.Read, FileShare.None);
            _streams.Add(stream);
            builder.AddFile(Path.GetFileName(path), stream);
        }
    }

    public async ValueTask DisposeAsync()
    {
        foreach (FileStream stream in _streams)
        {
            await stream.DisposeAsync();
        }

        FileSharedUtils.DeleteFiles(_paths);
    }
}
