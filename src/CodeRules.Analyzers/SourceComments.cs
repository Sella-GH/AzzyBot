using System;
using System.Collections.Generic;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.Text;

namespace CodeRules.Analyzers;

/// <summary>
/// Reads the comments that a person wrote for a reader, as the reader sees them.
/// </summary>
internal static class SourceComments
{
    private const string SuppressionMarker = "NOSONAR";

    private static readonly string[] ToolPrefixes = ["language=", "lang=", "ReSharper", "cspell:", "@formatter:", "csharpier-ignore", "spell-checker:"];

    /// <summary>
    /// Gets the comments of a file, without documentation comments, comments in directive lines and comments that a tool reads.
    /// </summary>
    /// <param name="root">The root of the file.</param>
    /// <param name="text">The text of the file.</param>
    /// <returns>The lines of each comment, where <c language="csharp">//</c> lines that follow each other with nothing but white space between them are one comment.</returns>
    internal static IEnumerable<IReadOnlyList<SyntaxTrivia>> Read(SyntaxNode root, SourceText text)
    {
        List<SyntaxTrivia> lines = [];
        int nextLine = 0;

        // The comment of a directive line is part of the directive, which this walk does not enter.
        foreach (SyntaxTrivia trivia in root.DescendantTrivia().Where(static trivia => IsForReader(in trivia)))
        {
            int line = text.Lines.GetLineFromPosition(trivia.SpanStart).LineNumber;
            bool isOwnLine = trivia.IsKind(SyntaxKind.SingleLineCommentTrivia) && IsAlone(in trivia, text);
            if (lines.Count is > 0 && (!isOwnLine || line != nextLine))
            {
                yield return lines;

                lines = [];
            }

            lines.Add(trivia);
            nextLine = line + 1;

            if (!isOwnLine)
            {
                yield return lines;

                lines = [];
            }
        }

        if (lines.Count is > 0)
            yield return lines;
    }

    /// <summary>
    /// Gets whether nothing but white space stands before a comment on its line.
    /// </summary>
    /// <param name="comment">The comment.</param>
    /// <param name="text">The text of the file.</param>
    /// <returns><see langword="false"/> for a comment behind something else.</returns>
    internal static bool IsAlone(in SyntaxTrivia comment, SourceText text)
    {
        int start = text.Lines.GetLineFromPosition(comment.SpanStart).Start;

        return string.IsNullOrWhiteSpace(text.ToString(TextSpan.FromBounds(start, comment.SpanStart)));
    }

    /// <summary>
    /// Gets the text of a comment without its delimiters and the white space around it.
    /// </summary>
    /// <param name="comment">A <c language="csharp">//</c> or <c language="csharp">/* */</c> comment.</param>
    /// <returns>The text, which is empty for a comment without one.</returns>
    internal static string GetContent(in SyntaxTrivia comment)
    {
        string written = comment.ToString();
        if (comment.IsKind(SyntaxKind.SingleLineCommentTrivia))
            return written[2..].Trim();

        // A block comment without its end is a compiler error, which the analyser still has to read.
        int end = (written.Length is >= 4 && written.EndsWith("*/", StringComparison.Ordinal))
            ? written.Length - 2
            : written.Length;

        return written[2..end].Trim();
    }

    private static bool IsForReader(in SyntaxTrivia trivia)
    {
        if (!trivia.IsKind(SyntaxKind.SingleLineCommentTrivia) && !trivia.IsKind(SyntaxKind.MultiLineCommentTrivia))
            return false;

        if (IsDocumentation(trivia.ToString()))
            return false;

        string content = GetContent(in trivia);

        return content.IndexOf(SuppressionMarker, StringComparison.Ordinal) is < 0
            && !ToolPrefixes.Any(prefix => content.StartsWith(prefix, StringComparison.OrdinalIgnoreCase));
    }

    /// <summary>
    /// Gets whether a text is a documentation comment.
    /// A parser that does not read documentation, as in a build without a documentation file, gives it the kind of a plain comment.
    /// </summary>
    private static bool IsDocumentation(string written)
        => (written.StartsWith("///", StringComparison.Ordinal) && !written.StartsWith("////", StringComparison.Ordinal))
            || (written.Length is > 4 && written.StartsWith("/**", StringComparison.Ordinal) && written[3] is not '*');
}
