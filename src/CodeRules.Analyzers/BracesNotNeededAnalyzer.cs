using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Text;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0007: reports the braces around the body of an <see langword="if"/> without <see langword="else"/> when the body is one statement on one line.
/// This is the other direction of <see cref="BracesRequiredAnalyzer"/>: every other body keeps its braces.
/// </summary>
/// <remarks>
/// The braces also stay when the condition spans several lines, when the statement is a declaration or a labelled statement, when it is or holds an <see langword="if"/>, and when a comment or a directive stands in the block or next to its braces.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class BracesNotNeededAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.BracesNotNeeded,
        "Braces not needed",
        "Remove the braces around the single-line body of this 'if' statement",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "An if without else whose body is one statement on one line goes without braces."
    );

    /// <inheritdoc/>
    public override ImmutableArray<DiagnosticDescriptor> SupportedDiagnostics
        => [Rule];

    /// <inheritdoc/>
    public override void Initialize(AnalysisContext context)
    {
        context.ConfigureGeneratedCodeAnalysis(GeneratedCodeAnalysisFlags.None);
        context.EnableConcurrentExecution();
        context.RegisterSyntaxNodeAction(AnalyzeIf, SyntaxKind.IfStatement);
    }

    private static void AnalyzeIf(SyntaxNodeAnalysisContext context)
    {
        // An "if" with an "else", and the "else if" of a chain, keep braces on every branch.
        if (context.Node is not IfStatementSyntax { Parent: not ElseClauseSyntax, Else: null, Statement: BlockSyntax block } ifStatement)
            return;

        // IDE0011 and RCS1001 ask for braces when the condition spans more than one line.
        if (!LineSpans.IsOnOneLine(ifStatement.SyntaxTree, TextSpan.FromBounds(ifStatement.IfKeyword.SpanStart, ifStatement.CloseParenToken.Span.End), context.CancellationToken))
            return;

        if (block.Statements.Count is not 1)
            return;

        StatementSyntax statement = block.Statements[0];

        // A declaration cannot be an embedded statement.
        if (statement is LocalDeclarationStatementSyntax or LocalFunctionStatementSyntax or LabeledStatementSyntax)
            return;

        // A nested "if" without braces could take an "else" that follows.
        if (statement.DescendantNodesAndSelf().Any(static node => node is IfStatementSyntax))
            return;

        // A comment between the condition and the opening brace belongs to the closing parenthesis.
        if (ifStatement.CloseParenToken.TrailingTrivia.Concat(block.DescendantTrivia()).Any(static trivia => !trivia.IsKind(SyntaxKind.WhitespaceTrivia) && !trivia.IsKind(SyntaxKind.EndOfLineTrivia)))
            return;

        if (LineSpans.IsOnOneLine(statement, context.CancellationToken))
            context.ReportDiagnostic(Diagnostic.Create(Rule, block.GetLocation()));
    }
}
