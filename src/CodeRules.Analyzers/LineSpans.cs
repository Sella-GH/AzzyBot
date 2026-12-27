using System.Threading;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Text;

namespace CodeRules.Analyzers;

/// <summary>
/// Tells whether a part of a source text stands on one line, for the rules on layout.
/// </summary>
internal static class LineSpans
{
    /// <summary>
    /// Gets whether the node, without its leading and trailing trivia, starts and ends on the same line.
    /// </summary>
    /// <param name="node">The node.</param>
    /// <param name="cancellationToken">A token to cancel the analysis.</param>
    /// <returns><see langword="true"/> for a node on one line.</returns>
    internal static bool IsOnOneLine(SyntaxNode node, CancellationToken cancellationToken)
        => IsOnOneLine(node.SyntaxTree, node.Span, cancellationToken);

    /// <summary>
    /// Gets whether a span starts and ends on the same line.
    /// </summary>
    /// <param name="tree">The tree of the span.</param>
    /// <param name="span">The span.</param>
    /// <param name="cancellationToken">A token to cancel the analysis.</param>
    /// <returns><see langword="true"/> for a span on one line.</returns>
    internal static bool IsOnOneLine(SyntaxTree tree, in TextSpan span, CancellationToken cancellationToken)
    {
        FileLinePositionSpan lines = tree.GetLineSpan(span, cancellationToken);
        return lines.StartLinePosition.Line == lines.EndLinePosition.Line;
    }
}
