using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Diagnostics;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0027: reports an <see langword="if"/>, a <see langword="switch"/> and a loop in a test method, because logic in a test can have errors of its own.
/// </summary>
/// <remarks>
/// Of statements inside each other only the outermost one is reported.
/// What a test method is, <see cref="TestTypes"/> says.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class TestLogicAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.TestLogic,
        "Logic in a test",
        "This test holds '{0}', give each case to a theory or move the logic into a helper",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "Logic in a test can have errors of its own, and nobody tests it. A list of cases is a theory, and a check of each element is Assert.All."
    );

    /// <inheritdoc/>
    public override ImmutableArray<DiagnosticDescriptor> SupportedDiagnostics
        => [Rule];

    /// <inheritdoc/>
    public override void Initialize(AnalysisContext context)
    {
        context.ConfigureGeneratedCodeAnalysis(GeneratedCodeAnalysisFlags.None);
        context.EnableConcurrentExecution();
        context.RegisterSyntaxNodeAction(AnalyzeMethod, SyntaxKind.MethodDeclaration);
    }

    private static void AnalyzeMethod(SyntaxNodeAnalysisContext context)
    {
        if (context.ContainingSymbol is not IMethodSymbol method || !TestTypes.IsTest(method))
            return;

        foreach (SyntaxToken keyword in context.Node.DescendantNodes(static node => !IsLogic(node)).OfType<StatementSyntax>().Where(IsLogic).Select(GetKeyword))
        {
            context.ReportDiagnostic(Diagnostic.Create(Rule, keyword.GetLocation(), keyword.ValueText));
        }
    }

    private static SyntaxToken GetKeyword(StatementSyntax statement)
        => (statement is CommonForEachStatementSyntax loop) ? loop.ForEachKeyword : statement.GetFirstToken();

    private static bool IsLogic(SyntaxNode node)
        => node is IfStatementSyntax or SwitchStatementSyntax or CommonForEachStatementSyntax or ForStatementSyntax or WhileStatementSyntax or DoStatementSyntax;
}
