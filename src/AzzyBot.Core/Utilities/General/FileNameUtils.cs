using System;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.Text;

namespace AzzyBot.Core.Utilities.General;

public static class FileNameUtils
{
    private const int ZeroWidthNonJoiner = 0x200C;
    private const int ZeroWidthJoiner = 0x200D;

    /// <summary>
    /// Reduces a file name from a user to its last path segment the way AzuraCast stores the path of an uploaded file.
    /// A slash and a backslash both separate segments, control, format, private use and unassigned characters are removed, and an empty segment, a dot or two dots is refused.
    /// </summary>
    /// <param name="name">The name as the user gave it.</param>
    /// <param name="safeName">The name of the file without any folder.</param>
    /// <returns><see langword="false"/> when no usable name is left.</returns>
    public static bool TryGetSafeFileName(string? name, [NotNullWhen(true)] out string? safeName)
    {
        safeName = null;
        if (name is null)
            return false;

        // AzuraCast normalises the path of an upload in backend/src/Flysystem/Normalizer/WhitespacePathNormalizer.php at commit 71fa236.
        ReadOnlySpan<char> segment = name.AsSpan(name.AsSpan().LastIndexOfAny('/', '\\') + 1);
        StringBuilder builder = new(segment.Length);
        Span<char> buffer = stackalloc char[2];
        foreach (Rune rune in segment.EnumerateRunes())
        {
            if (!IsRemoved(in rune))
                builder.Append(buffer[..rune.EncodeToUtf16(buffer)]);
        }

        string candidate = builder.ToString();
        if (string.IsNullOrWhiteSpace(candidate) || string.Equals(candidate, ".", StringComparison.Ordinal) || string.Equals(candidate, "..", StringComparison.Ordinal))
            return false;

        safeName = candidate;

        return true;
    }

    private static bool IsRemoved(in Rune rune)
        => rune.Value is not (ZeroWidthNonJoiner or ZeroWidthJoiner)
            && Rune.GetUnicodeCategory(rune) is UnicodeCategory.Control or UnicodeCategory.Format or UnicodeCategory.PrivateUse or UnicodeCategory.OtherNotAssigned;
}
