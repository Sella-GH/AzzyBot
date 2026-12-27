using System.Collections.Immutable;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0018: reports a task that is assigned to a discard, because that only silences the warning about a task that nobody awaits.
/// </summary>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class DiscardedTaskAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.DiscardedTask,
        "Discarded task",
        "Await the task, return it or hand it to the tracker instead of discarding it",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "Nobody sees the exception of a discarded task, and the program can end before its work does."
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
        TaskTypes types = new(context.Compilation);

        context.RegisterOperationAction(operationContext => AnalyzeAssignment(in operationContext, types), OperationKind.SimpleAssignment);
    }

    private static void AnalyzeAssignment(in OperationAnalysisContext context, TaskTypes types)
    {
        if (context.Operation is ISimpleAssignmentOperation { Target: IDiscardOperation } assignment && types.IsTask(FunctionBody.RemoveConversions(assignment.Value).Type))
            context.ReportDiagnostic(Diagnostic.Create(Rule, assignment.Syntax.GetLocation()));
    }
}
