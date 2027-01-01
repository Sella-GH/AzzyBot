using System;
using System.IO;
using System.Text;

namespace AzzyBot.Bot.IntegrationTests.AzuraCast;

/// <summary>
/// Writes the smallest MP3 file with tags: an ID3v2.3 tag in front of one silent frame.
/// </summary>
internal static class FakeSong
{
    public static byte[] Create(string title, string? artist)
    {
        using MemoryStream frames = new();
        WriteFrame(frames, "TIT2", title);
        if (artist is not null)
            WriteFrame(frames, "TPE1", artist);

        // One frame of MPEG 1 Layer III with 128 kbit/s and 44.1 kHz.
        byte[] audio = new byte[417];
        ReadOnlySpan<byte> audioHeader = [0xFF, 0xFB, 0x90, 0x00];
        audioHeader.CopyTo(audio);

        // The size has seven bits in each byte, and these tags need two of them.
        int size = int.CreateChecked(frames.Length);
        byte[] header = [.. "ID3"u8, 3, 0, 0, 0, 0, byte.CreateChecked(size >> 7), byte.CreateChecked(size & 0x7F)];

        return [.. header, .. frames.ToArray(), .. audio];
    }

    private static void WriteFrame(MemoryStream stream, string id, string text)
    {
        stream.Write(Encoding.ASCII.GetBytes(id));
        stream.Write([0, 0, 0, byte.CreateChecked(text.Length + 1), 0, 0, 0]);
        stream.Write(Encoding.Latin1.GetBytes(text));
    }
}
