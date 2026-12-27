using System.Collections.Immutable;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Diagnostics;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0010: reports an <see langword="async"/> method that checks an argument, because its exception appears only at the <see langword="await"/> and not at the call.
/// The check goes into a method without <see langword="async"/> that returns the task of a second one.
/// </summary>
/// <remarks>
/// What a check is, <see cref="ArgumentChecks"/> says.
/// Skipped: test projects (<c language="xml">IsTestProject</c>), a check after the first <see langword="await"/>, an <c language="csharp">async void</c> method, which has no task to return, the entry point of a program, and local functions and lambdas, whose caller is the method around them.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class AsyncArgumentCheckAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.AsyncArgumentCheck,
        "Argument check in an async method",
        "'{0}' is async and checks an argument, check it in a method without async that returns the task of a second method",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "A wrong argument is a mistake of the caller, so the exception comes at the call. An async method keeps it in its task until somebody awaits it."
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
        if (TestProjectDetector.IsTestProject(context.Options))
            return;

        ArgumentChecks checks = new(context.Compilation);
        IMethodSymbol? entryPoint = context.Compilation.GetEntryPoint(context.CancellationToken);

        context.RegisterOperationAction(operationContext => AnalyzeMethod(in operationContext, checks, entryPoint), OperationKind.MethodBody);
    }

    private static void AnalyzeMethod(in OperationAnalysisContext context, ArgumentChecks checks, IMethodSymbol? entryPoint)
    {
        if (context.ContainingSymbol is not IMethodSymbol { IsAsync: true, ReturnsVoid: false } method || SymbolEqualityComparer.Default.Equals(method, entryPoint) || !checks.HasCheckBeforeWaiting(context.Operation))
            return;

        context.ReportDiagnostic(Diagnostic.Create(Rule, method.Locations[0], method.Name));
    }
}
