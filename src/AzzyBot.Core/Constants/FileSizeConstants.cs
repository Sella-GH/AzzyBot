namespace AzzyBot.Core.Constants;

public static class FileSizeConstants
{
    /// <summary>
    /// The maximum size in bytes, about 49.9 MB, of a file that is uploaded to AzuraCast.
    /// </summary>
    public const int AzuraFileSize = 52323942;

    /// <summary>
    /// The maximum size in bytes, about 9.9 MB, of a file that is uploaded to Discord.
    /// </summary>
    public const int DiscordFileSize = 10380902;

    /// <summary>
    /// The maximum size in bytes, 256 MB, of an answer that the bot takes from another service.
    /// The bot holds every answer in memory as a whole, and this leaves room for a large file list and every media file.
    /// </summary>
    public const int MaxAnswerSize = 256 * 1024 * 1024;
}
