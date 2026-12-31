using System.Collections.Immutable;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Diagnostics;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0028: reports every <c language="csharp">#region</c>, because an editor folds it and hides the code in it.
/// </summary>
/// <remarks>
/// A region in code that an <c language="csharp">#if</c> leaves out is reported too, so the result does not depend on the configuration of the build.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class RegionAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.Region,
        "Region",
        "Remove the '#region' and its '#endregion', and split the type when it needs them to be read",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "An editor folds a region, so the reader does not see the code in it."
    );

    /// <inheritdoc/>
    public override ImmutableArray<DiagnosticDescriptor> SupportedDiagnostics
        => [Rule];

    /// <inheritdoc/>
    public override void Initialize(AnalysisContext context)
    {
        context.ConfigureGeneratedCodeAnalysis(GeneratedCodeAnalysisFlags.None);
        context.EnableConcurrentExecution();
        context.RegisterSyntaxTreeAction(AnalyzeTree);
    }

    private static void AnalyzeTree(SyntaxTreeAnalysisContext context)
    {
#pragma warning disable MA0045 // The callback of an analyser is synchronous, and the tree of a parsed file is in memory (2026-12-31).
        SyntaxNode root = context.Tree.GetRoot(context.CancellationToken);
#pragma warning restore MA0045

        for (DirectiveTriviaSyntax? region = root.GetFirstDirective(IsRegion); region is not null; region = region.GetNextDirective(IsRegion))
        {
            context.ReportDiagnostic(Diagnostic.Create(Rule, region.GetLocation()));
        }
    }

    private static bool IsRegion(DirectiveTriviaSyntax directive)
        => directive.IsKind(SyntaxKind.RegionDirectiveTrivia);
}
