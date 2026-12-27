using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Diagnostics;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0014: reports <c language="csharp">TaskCanceledException</c> in a <see langword="catch"/> or in its filter, because many asynchronous methods throw the base type <c language="csharp">OperationCanceledException</c>, which it misses.
/// </summary>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class CancellationCatchAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.CancellationCatch,
        "TaskCanceledException in a catch",
        "Name 'OperationCanceledException' instead of 'TaskCanceledException'",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "Many asynchronous methods throw the base type, so a catch of the derived one misses them. The time limit of HttpClient is told apart by its inner TimeoutException or by the token of the caller."
    );

    /// <inheritdoc/>
    public override ImmutableArray<DiagnosticDescriptor> SupportedDiagnostics
        => [Rule];

    /// <inheritdoc/>
    public override void Initialize(AnalysisContext context)
    {
        context.ConfigureGeneratedCodeAnalysis(GeneratedCodeAnalysisFlags.None);
        context.EnableConcurrentExecution();
        context.RegisterCompilationStartAction(OnCompilationStart);
    }

    private static void OnCompilationStart(CompilationStartAnalysisContext context)
    {
        if (context.Compilation.GetTypeByMetadataName("System.Threading.Tasks.TaskCanceledException") is not { } cancelled)
            return;

        context.RegisterSyntaxNodeAction(nodeContext => AnalyzeCatch(in nodeContext, cancelled), SyntaxKind.CatchClause);
    }

    private static void AnalyzeCatch(in SyntaxNodeAnalysisContext context, INamedTypeSymbol cancelled)
    {
        if (context.Node is not CatchClauseSyntax clause)
            return;

        ImmutableArray<SyntaxNode?> parts = [clause.Declaration?.Type, clause.Filter];

        foreach (SimpleNameSyntax name in parts.OfType<SyntaxNode>().SelectMany(static part => part.DescendantNodesAndSelf()).OfType<SimpleNameSyntax>())
        {
            ISymbol? symbol = context.SemanticModel.GetSymbolInfo(name, context.CancellationToken).Symbol;
            if (symbol is IAliasSymbol alias)
                symbol = alias.Target;

            if (SymbolEqualityComparer.Default.Equals(symbol, cancelled))
                context.ReportDiagnostic(Diagnostic.Create(Rule, name.GetLocation()));
        }
    }
}
