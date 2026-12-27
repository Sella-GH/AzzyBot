using System.Collections.Generic;
using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0012: reports a method, a local function or a lambda that returns the task of a call instead of awaiting it.
/// </summary>
/// <remarks>
/// Skipped:
/// a function that checks an argument (see <see cref="ArgumentChecks"/>), because RUL0010 asks for this form there,
/// one that cannot be <see langword="async"/> (see <see cref="AwaitSupport"/>),
/// one that returns only completed tasks or somewhere <see langword="null"/>, <see langword="default"/> or something else that cannot be awaited,
/// and one that returns from a <see langword="try"/>, <see langword="using"/> or <see langword="lock"/>, where an <see langword="await"/> changes what the block covers.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class ReturnedTaskAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.ReturnedTask,
        "Returned task",
        "Await the task instead of returning it",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "A using or a try around the call lasts as long as the task when the method awaits it, and the method appears in the stack trace. Only a method that checks an argument returns the task."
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
        ArgumentChecks checks = new(context.Compilation);
        TaskTypes types = new(context.Compilation);
        INamedTypeSymbol? expressionType = ExpressionTrees.GetExpressionType(context.Compilation);

        context.RegisterOperationAction(operationContext => AnalyzeFunction(in operationContext, checks, types, expressionType), OperationKind.MethodBody, OperationKind.LocalFunction, OperationKind.AnonymousFunction);
    }

    private static void AnalyzeFunction(in OperationAnalysisContext context, ArgumentChecks checks, TaskTypes types, INamedTypeSymbol? expressionType)
    {
        IOperation function = context.Operation;
        IMethodSymbol? method = function switch
        {
            ILocalFunctionOperation local => local.Symbol,
            IAnonymousFunctionOperation { Body: not null } lambda => lambda.Symbol,
            _ => context.ContainingSymbol as IMethodSymbol
        };

        if (method is null or { IsAsync: true } || !types.IsTask(method.ReturnType) || !AwaitSupport.CanAwait(method, function))
            return;

        IReadOnlyList<IOperation> returned = [.. FunctionBody.GetOperations(function)
            .OfType<IReturnOperation>()
            .Select(static operation => operation.ReturnedValue)
            .OfType<IOperation>()
            .Select(FunctionBody.RemoveConversions)];

        if (!returned.All(types.CanBeAwaited) || returned.All(types.IsCompleted) || returned.Any(value => AwaitSupport.IsInBlockThatEndsEarly(value, function)))
            return;

        if (checks.HasCheck(function) || (function is IAnonymousFunctionOperation { Body: { } body } && ExpressionTrees.IsInExpressionTree(body, expressionType)))
            return;

        foreach (IOperation value in returned)
        {
            context.ReportDiagnostic(Diagnostic.Create(Rule, value.Syntax.GetLocation()));
        }
    }
}
