using System.Collections.Immutable;
using System.Linq;
using System.Threading;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Text;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0009: reports a wrapped statement with an open end, or with a multi-line conditional expression, that is not followed by a blank line.
/// The lines of such a statement read as a block whose end nothing marks, and the blank line sets the block apart from the next statement.
/// </summary>
/// <remarks>
/// The statements checked are an expression statement, a local declaration, <c language="csharp">return</c>, <c language="csharp">throw</c> and <c language="csharp">yield return</c>.
/// The end is open when the last line begins with an operator, the dot of a call chain, or an argument or value of its own, or when a string over several lines ends on it.
/// A last line that begins with a closing bracket, or that holds only the semicolon, marks the end itself.
/// A conditional counts wherever it stands in the statement, but one of a nested statement, such as the body of a lambda, belongs to that statement.
/// The last statement of a block or a switch section needs no blank line, because the closing brace or the next label follows.
/// Top-level statements are checked like those of a block, and the last one of them needs none.
/// An expression-bodied member, a field and a property initialiser are not statements, and the blank line between members (RCS0010) already sets them apart.
/// A conditional in the header of a compound statement, such as the condition of an <c language="csharp">if</c>, is not checked.
/// A conditional on one line needs no blank line, and RUL0008 says which one stands on one line.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class WrappedStatementBlankLineAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.WrappedStatementBlankLine,
        "Blank line after a wrapped statement",
        "Put a blank line after this statement, which is wrapped over several lines",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "A statement over several lines is followed by a blank line when no closing bracket begins its last line, or when it holds a conditional expression over three lines, unless it is the last statement of its block."
    );

    /// <inheritdoc/>
    public override ImmutableArray<DiagnosticDescriptor> SupportedDiagnostics
        => [Rule];

    /// <inheritdoc/>
    public override void Initialize(AnalysisContext context)
    {
        context.ConfigureGeneratedCodeAnalysis(GeneratedCodeAnalysisFlags.None);
        context.EnableConcurrentExecution();
        context.RegisterSyntaxNodeAction
        (
            Analyze,
            SyntaxKind.ExpressionStatement,
            SyntaxKind.LocalDeclarationStatement,
            SyntaxKind.ReturnStatement,
            SyntaxKind.ThrowStatement,
            SyntaxKind.YieldReturnStatement
        );
    }

    private static void Analyze(SyntaxNodeAnalysisContext context)
    {
        if (context.Node is not StatementSyntax statement || LineSpans.IsOnOneLine(statement, context.CancellationToken))
            return;

        if (!HasOpenEnd(statement, context.CancellationToken) && !HoldsMultiLineConditional(statement, context.CancellationToken))
            return;

        if (!IsFollowedByStatement(statement))
            return;

        SyntaxToken last = statement.GetLastToken();
        if (StartsWithBlankLine(last.GetNextToken().LeadingTrivia))
            return;

        context.ReportDiagnostic(Diagnostic.Create(Rule, last.GetLocation()));
    }

    private static bool HasOpenEnd(StatementSyntax statement, CancellationToken cancellationToken)
    {
#pragma warning disable MA0045 // The callback of an analyser is synchronous, and the text of a parsed tree is in memory (2027-01-02).
        SourceText text = statement.SyntaxTree.GetText(cancellationToken);
#pragma warning restore MA0045
        int lineStart = text.Lines.GetLineFromPosition(statement.Span.End).Start;
        // In a string over several lines this is a token of the string, so a bracket in its text closes nothing.
        SyntaxToken first = statement.FindToken(lineStart);

        return IsInInterpolation(in first, statement)
            || (!first.IsKind(SyntaxKind.CloseParenToken)
                && !first.IsKind(SyntaxKind.CloseBraceToken)
                && !first.IsKind(SyntaxKind.CloseBracketToken)
                && !first.IsKind(SyntaxKind.SemicolonToken));
    }

    /// <summary>
    /// Tells whether the token stands in a value of an interpolated string, where a bracket closes a part of the string and not the statement.
    /// </summary>
    private static bool IsInInterpolation(in SyntaxToken token, StatementSyntax statement)
        => token.Parent?.AncestorsAndSelf()
            .TakeWhile(node => node != statement)
            .Any(static node => node is InterpolationSyntax) is true;

    private static bool HoldsMultiLineConditional(StatementSyntax statement, CancellationToken cancellationToken)
        => statement.DescendantNodes(child => child == statement || child is not StatementSyntax)
            .OfType<ConditionalExpressionSyntax>()
            .Any(conditional => !LineSpans.IsOnOneLine(conditional, cancellationToken));

    private static bool StartsWithBlankLine(in SyntaxTriviaList trivia)
    {
        foreach (SyntaxTrivia item in trivia)
        {
            if (item.IsKind(SyntaxKind.EndOfLineTrivia))
                return true;

            if (!item.IsKind(SyntaxKind.WhitespaceTrivia))
                return false;
        }

        return false;
    }

    private static bool IsFollowedByStatement(StatementSyntax statement)
        => statement.Parent switch
        {
            BlockSyntax block => statement != block.Statements.Last(),
            SwitchSectionSyntax section => statement != section.Statements.Last(),
            // A top-level statement is wrapped in a member of the file, and type declarations may follow the last one.
            GlobalStatementSyntax { Parent: CompilationUnitSyntax file } member => member != file.Members.OfType<GlobalStatementSyntax>().Last(),
            // A label stands before its statement, and what follows is found from there.
            LabeledStatementSyntax labelled => IsFollowedByStatement(labelled),
            _ => false
        };
}
