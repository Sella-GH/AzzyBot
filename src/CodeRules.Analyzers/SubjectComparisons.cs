using System.Runtime.InteropServices;

using Microsoft.CodeAnalysis.CSharp;

namespace CodeRules.Analyzers;

/// <summary>
/// The comparisons of one chain that have the same subject, counted by what they say about its value.
/// </summary>
[StructLayout(LayoutKind.Auto)]
internal readonly record struct SubjectComparisons
{
    public required int Equal { get; init; }
    public required int NotEqual { get; init; }
    public required bool HasLowerBound { get; init; }
    public required bool HasUpperBound { get; init; }

    internal SubjectComparisons Add(SyntaxKind comparison)
#pragma warning disable IDE0072 // The kinds of syntax are hundreds, and only a comparison arrives here (2026-12-24).
        => comparison switch
        {
            SyntaxKind.EqualsExpression => this with { Equal = Equal + 1 },
            SyntaxKind.NotEqualsExpression => this with { NotEqual = NotEqual + 1 },
            SyntaxKind.GreaterThanExpression or SyntaxKind.GreaterThanOrEqualExpression => this with { HasLowerBound = true },
            _ => this with { HasUpperBound = true }
        };
#pragma warning restore IDE0072

    /// <summary>
    /// A range (<c language="csharp">x &gt;= a &amp;&amp; x &lt;= b</c> and <c language="csharp">x &lt; a || x &gt; b</c>), two alternatives (<c language="csharp">x == A || x == B</c>) or two exclusions (<c language="csharp">x != A &amp;&amp; x != B</c>).
    /// </summary>
    internal bool IsPatternCandidate(SyntaxKind chainKind)
        => IsRange || HasTwoAlternatives(chainKind) || HasTwoExclusions(chainKind);

    private bool IsRange
        => HasLowerBound && HasUpperBound;

    private bool HasTwoAlternatives(SyntaxKind chainKind)
        => chainKind is SyntaxKind.LogicalOrExpression && Equal is >= 2;

    private bool HasTwoExclusions(SyntaxKind chainKind)
        => chainKind is SyntaxKind.LogicalAndExpression && NotEqual is >= 2;
}
