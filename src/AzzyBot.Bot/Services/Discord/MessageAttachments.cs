using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Core.Utilities.General;

using DSharpPlus.Entities;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// The files of one message. Disposing closes them and deletes every one, the ones that were not attached too.
/// </summary>
internal sealed class MessageAttachments : IAsyncDisposable
{
    private readonly IReadOnlyList<(string Path, string Name)> _files;
    private readonly List<FileStream> _streams = [];

    public MessageAttachments(IReadOnlyList<string> paths)
        => _files = [.. paths.Select(static path => (path, Path.GetFileName(path)))];

    /// <summary>
    /// Holds one file, which the message shows under another name than the one on the disk.
    /// </summary>
    public MessageAttachments(string path, string name)
        => _files = [(path, name)];

    /// <summary>
    /// Attaches the files in their order under their names, as long as all of them together stay within the limit.
    /// </summary>
    /// <param name="builder">The message.</param>
    /// <param name="sizeLimit">The most bytes that the files of the message may have together.</param>
    /// <returns><see langword="true"/> when the message holds every file.</returns>
    public bool AttachTo(DiscordMessageBuilder builder, long sizeLimit)
    {
        ArgumentNullException.ThrowIfNull(builder);

        long size = 0;
        foreach ((string path, string name) in _files)
        {
            size += new FileInfo(path).Length;
            if (size > sizeLimit)
                return false;

            FileStream stream = new(path, FileMode.Open, FileAccess.Read, FileShare.None);
            _streams.Add(stream);
            builder.AddFile(name, stream);
        }

        return true;
    }

    public async ValueTask DisposeAsync()
    {
        foreach (FileStream stream in _streams)
        {
            await stream.DisposeAsync();
        }

        FileSharedUtils.DeleteFiles(_files.Select(static file => file.Path));
    }
}
