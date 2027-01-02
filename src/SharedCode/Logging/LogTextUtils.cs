#nullable enable

using System;
using System.Text;

namespace SharedCode.Logging;

/// <summary>
/// Keeps a text from outside, such as a name from a file or the message of an exception, from adding an entry of its own to a log.
/// </summary>
// No method of the framework does this: ReplaceLineEndings leaves the other control characters, such as an escape, where they are.
internal static class LogTextUtils
{
    private const string LineIndent = "    ";

    /// <summary>
    /// Replaces each control character and the line and paragraph separators U+2028 and U+2029 with <paramref name="replacement"/>.
    /// </summary>
    /// <returns>The cleaned text, or <paramref name="text"/> itself when it holds none of these characters.</returns>
    public static string Clean(string text, char replacement = ' ')
    {
        ArgumentNullException.ThrowIfNull(text);

        StringBuilder? cleaned = null;
        for (int i = 0; i < text.Length; i++)
        {
            if (char.IsControl(text[i]) || (text[i] is '\u2028' or '\u2029'))
            {
                cleaned ??= new(text);
                cleaned[i] = replacement;
            }
        }

        return cleaned?.ToString() ?? text;
    }

    /// <summary>
    /// Cleans a text that has several lines, such as an exception with its stack trace, and indents each of them, so none looks like an entry of the log.
    /// </summary>
    public static string CleanLines(string text)
    {
        ArgumentNullException.ThrowIfNull(text);

        string[] lines = text.ReplaceLineEndings("\n").Split('\n');
        for (int i = 0; i < lines.Length; i++)
        {
            lines[i] = LineIndent + Clean(lines[i]);
        }

        return string.Join(Environment.NewLine, lines);
    }
}
