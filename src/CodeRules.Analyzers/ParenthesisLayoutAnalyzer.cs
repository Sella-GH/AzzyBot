using System.Collections.Generic;
using System.Collections.Immutable;
using System.Threading;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Diagnostics;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0006: reports a multi-line argument list, attribute argument list or parameter list whose opening or closing parenthesis is not on a line of its own.
/// The parentheses stand on their own lines, so the list reads as a block.
/// </summary>
/// <remarks>
/// A list is multi-line when an item starts on another line than the opening parenthesis.
/// A list whose items all start on that line is not reported, even when the last item spans lines, such as a lambda with a block body.
/// The opening parenthesis is on its own line when the token before it ends on an earlier line and the first item starts on a later line. The closing parenthesis is on its own line when the token before it ends on an earlier line.
/// What follows the closing parenthesis is not checked, and neither is the indentation.
/// Skipped: the parameter list of a lambda or an anonymous method, a bracketed list (an indexer or an element access) and a list without items.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class ParenthesisLayoutAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.ParenthesisLayout,
        "Parenthesis layout",
        "Put the parentheses of this multi-line {0} list on their own lines",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "A multi-line argument or parameter list has its opening and its closing parenthesis on lines of their own, aligned with the member, not trailing the name."
    );

    /// <inheritdoc/>
    public override ImmutableArray<DiagnosticDescriptor> SupportedDiagnostics
        => [Rule];

    /// <inheritdoc/>
    public override void Initialize(AnalysisContext context)
    {
        context.ConfigureGeneratedCodeAnalysis(GeneratedCodeAnalysisFlags.None);
        context.EnableConcurrentExecution();
        context.RegisterSyntaxNodeAction(AnalyzeArguments, SyntaxKind.ArgumentList);
        context.RegisterSyntaxNodeAction(AnalyzeAttributeArguments, SyntaxKind.AttributeArgumentList);
        context.RegisterSyntaxNodeAction(AnalyzeParameters, SyntaxKind.ParameterList);
    }

    private static void AnalyzeArguments(SyntaxNodeAnalysisContext context)
    {
        if (context.Node is ArgumentListSyntax list)
            Check(in context, list.OpenParenToken, list.CloseParenToken, list.Arguments, "argument");
    }

    private static void AnalyzeAttributeArguments(SyntaxNodeAnalysisContext context)
    {
        if (context.Node is AttributeArgumentListSyntax list)
            Check(in context, list.OpenParenToken, list.CloseParenToken, list.Arguments, "attribute argument");
    }

    private static void AnalyzeParameters(SyntaxNodeAnalysisContext context)
    {
        if (context.Node is ParameterListSyntax { Parent: not (ParenthesizedLambdaExpressionSyntax or AnonymousMethodExpressionSyntax) } list)
            Check(in context, list.OpenParenToken, list.CloseParenToken, list.Parameters, "parameter");
    }

    private static void Check(in SyntaxNodeAnalysisContext context, in SyntaxToken open, in SyntaxToken close, IReadOnlyList<SyntaxNode> items, string kind)
    {
        if (items.Count is 0 || open.IsMissing || close.IsMissing)
            return;

        SyntaxTree tree = context.Node.SyntaxTree;
        int openLine = tree.GetLineSpan(open.Span, context.CancellationToken).StartLinePosition.Line;
        int firstItemLine = tree.GetLineSpan(items[0].Span, context.CancellationToken).StartLinePosition.Line;
        bool isMultiLine = false;
        foreach (SyntaxNode item in items)
        {
            if (tree.GetLineSpan(item.Span, context.CancellationToken).StartLinePosition.Line != openLine)
                isMultiLine = true;
        }

        if (!isMultiLine)
            return;

        bool openIsAlone = EndsBefore(tree, open.GetPreviousToken(), openLine, context.CancellationToken) && firstItemLine > openLine;
        if (!openIsAlone)
        {
            context.ReportDiagnostic(Diagnostic.Create(Rule, open.GetLocation(), kind));
            return;
        }

        int closeLine = tree.GetLineSpan(close.Span, context.CancellationToken).StartLinePosition.Line;
        if (!EndsBefore(tree, close.GetPreviousToken(), closeLine, context.CancellationToken))
            context.ReportDiagnostic(Diagnostic.Create(Rule, close.GetLocation(), kind));
    }

    private static bool EndsBefore(SyntaxTree tree, in SyntaxToken previous, int line, CancellationToken cancellationToken)
        => previous.IsKind(SyntaxKind.None) || tree.GetLineSpan(previous.Span, cancellationToken).EndLinePosition.Line < line;
}
