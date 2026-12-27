using System;
using System.Collections.Immutable;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0020: reports an <c language="csharp">async void</c> method or local function whose name ends with <c language="csharp">Async</c>, because the suffix promises a task.
/// </summary>
/// <remarks>
/// Skipped: an override and an implementation of an interface, whose name another type dictates.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class AsyncVoidNameAnalyzer : DiagnosticAnalyzer
{
    private const string Suffix = "Async";

    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.AsyncVoidName,
        "Suffix Async on an async void method",
        "'{0}' returns nothing to await, so its name does not end with 'Async'",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "The suffix promises a task that the caller can await. RCS1047 reports it on other methods and not on async void."
    );

    /// <inheritdoc/>
    public override ImmutableArray<DiagnosticDescriptor> SupportedDiagnostics
        => [Rule];

    /// <inheritdoc/>
    public override void Initialize(AnalysisContext context)
    {
        context.ConfigureGeneratedCodeAnalysis(GeneratedCodeAnalysisFlags.None);
        context.EnableConcurrentExecution();
        context.RegisterSymbolAction(AnalyzeMethod, SymbolKind.Method);
        context.RegisterOperationAction(AnalyzeLocalFunction, OperationKind.LocalFunction);
    }

    private static void AnalyzeMethod(SymbolAnalysisContext context)
    {
        if (context.Symbol is IMethodSymbol method && IsMisnamed(method) && !ExposureHelper.IsDictatedByContract(method))
            context.ReportDiagnostic(Diagnostic.Create(Rule, method.Locations[0], method.Name));
    }

    private static void AnalyzeLocalFunction(OperationAnalysisContext context)
    {
        if (context.Operation is ILocalFunctionOperation { Symbol: { } function } && IsMisnamed(function))
            context.ReportDiagnostic(Diagnostic.Create(Rule, function.Locations[0], function.Name));
    }

    private static bool IsMisnamed(IMethodSymbol method)
        => method is { IsAsync: true, ReturnsVoid: true } && method.Name.EndsWith(Suffix, StringComparison.Ordinal);
}
