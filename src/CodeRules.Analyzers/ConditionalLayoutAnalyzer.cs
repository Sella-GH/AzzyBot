using System.Collections.Immutable;
using System.Globalization;
using System.Linq;
using System.Threading;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Text;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0008: reports a conditional expression that is wrapped although it fits on one line, and one that does not fit and is not written over three lines.
/// The three lines are the condition, the true branch and the false branch, so <c language="csharp">?</c> and <c language="csharp">:</c> are each the first token on their line.
/// </summary>
/// <remarks>
/// A conditional fits when the whole line, with its indentation and with what stands before and after the conditional, has at most 120 characters.
/// A nested conditional never fits, and neither does the one around it.
/// A conditional with a comment, a directive or a part that spans several lines cannot be joined, so it keeps its lines.
/// Both tokens are checked on their own, so a conditional with a wrapped <c language="csharp">?</c> and a trailing <c language="csharp">:</c> is reported once.
/// The indentation is not checked, and neither is what follows the tokens.
/// A conditional inside an interpolation hole or a larger expression is measured like any other, and one that does not fit there moves into a local.
/// A conditional reference expression (<c language="csharp">condition ? ref a : ref b</c>) is checked in the same way.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class ConditionalLayoutAnalyzer : DiagnosticAnalyzer
{
    private const int MaxLineLength = 120;
    private const string OnOneLine = "on one line, which has room for it";
    private const string OverThreeLines = "over three lines, with the '{0}' first on its own line";

    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.ConditionalLayout,
        "Conditional layout",
        "Write this conditional expression {0}",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "A conditional expression stands on one line when the line has at most 120 characters. A longer or a nested one is written over three lines: the condition, then the '?' with the true branch and the ':' with the false branch, each first on its line."
    );

    /// <inheritdoc/>
    public override ImmutableArray<DiagnosticDescriptor> SupportedDiagnostics
        => [Rule];

    /// <inheritdoc/>
    public override void Initialize(AnalysisContext context)
    {
        context.ConfigureGeneratedCodeAnalysis(GeneratedCodeAnalysisFlags.None);
        context.EnableConcurrentExecution();
        context.RegisterSyntaxNodeAction(Analyze, SyntaxKind.ConditionalExpression);
    }

    private static void Analyze(SyntaxNodeAnalysisContext context)
    {
        if (context.Node is not ConditionalExpressionSyntax conditional || conditional.QuestionToken.IsMissing || conditional.ColonToken.IsMissing)
            return;

        bool isOnOneLine = LineSpans.IsOnOneLine(conditional, context.CancellationToken);
        if (!IsNested(conditional) && Fits(conditional, isOnOneLine, context.CancellationToken))
        {
            if (!isOnOneLine)
                context.ReportDiagnostic(Diagnostic.Create(Rule, conditional.QuestionToken.GetLocation(), OnOneLine));

            return;
        }

        CheckWrapped(in context, conditional.QuestionToken);
        CheckWrapped(in context, conditional.ColonToken);
    }

    private static void CheckWrapped(in SyntaxNodeAnalysisContext context, in SyntaxToken token)
    {
        if (LineSpans.IsOnOneLine(context.Node.SyntaxTree, TextSpan.FromBounds(token.GetPreviousToken().Span.End, token.SpanStart), context.CancellationToken))
            context.ReportDiagnostic(Diagnostic.Create(Rule, token.GetLocation(), string.Format(CultureInfo.InvariantCulture, OverThreeLines, token.Text)));
    }

    private static bool Fits(ConditionalExpressionSyntax conditional, bool isOnOneLine, CancellationToken cancellationToken)
    {
        if (!isOnOneLine && !CanBeJoined(conditional, cancellationToken))
            return false;

#pragma warning disable MA0045 // The callback of an analyser is synchronous, and the text of a parsed tree is in memory (2026-12-23).
        TextLineCollection lines = conditional.SyntaxTree.GetText(cancellationToken).Lines;
#pragma warning restore MA0045
        int before = conditional.SpanStart - lines.GetLineFromPosition(conditional.SpanStart).Start;
        int after = lines.GetLineFromPosition(conditional.Span.End).End - conditional.Span.End;
        int length = (isOnOneLine) ? conditional.Span.Length : GetJoinedLength(conditional);

        return before + length + after is <= MaxLineLength;
    }

    private static int GetJoinedLength(ConditionalExpressionSyntax conditional)
        => conditional.Condition.Span.Length + " ? ".Length + conditional.WhenTrue.Span.Length + " : ".Length + conditional.WhenFalse.Span.Length;

    private static bool CanBeJoined(ConditionalExpressionSyntax conditional, CancellationToken cancellationToken)
        => LineSpans.IsOnOneLine(conditional.Condition, cancellationToken)
            && LineSpans.IsOnOneLine(conditional.WhenTrue, cancellationToken)
            && LineSpans.IsOnOneLine(conditional.WhenFalse, cancellationToken)
            && conditional.DescendantTrivia(conditional.Span).All(static trivia => trivia.IsKind(SyntaxKind.WhitespaceTrivia) || trivia.IsKind(SyntaxKind.EndOfLineTrivia));

    /// <summary>
    /// Says whether the conditional holds another one or stands in one.
    /// A lambda starts an expression of its own, so a conditional in its body is not nested in one around the lambda.
    /// </summary>
    private static bool IsNested(ConditionalExpressionSyntax conditional)
        => conditional.Ancestors().TakeWhile(static node => node is not (AnonymousFunctionExpressionSyntax or StatementSyntax or MemberDeclarationSyntax)).Any(static node => node is ConditionalExpressionSyntax)
            || conditional.DescendantNodes(static node => node is not AnonymousFunctionExpressionSyntax).Any(static node => node is ConditionalExpressionSyntax);
}
