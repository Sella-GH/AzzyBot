using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0013: reports a <see langword="catch"/> of every exception whose filter only leaves types out, because CA1031 is silent about it although it takes a bug as well.
/// </summary>
/// <remarks>
/// Skipped: a <see langword="catch"/> that throws, because the failure goes on, and a filter with any other condition.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class CatchFilterAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.CatchFilter,
        "Catch of everything except some types",
        "This 'catch' takes every exception that its filter does not name, name the types that it handles",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "A filter that only leaves types out takes a bug as well and hides it. A catch of everything stands at the top of an operation, with a suppression that gives its reason."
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
        ExceptionTypes types = new(context.Compilation);

        context.RegisterOperationAction(operationContext => AnalyzeCatch(in operationContext, types), OperationKind.CatchClause);
    }

    private static void AnalyzeCatch(in OperationAnalysisContext context, ExceptionTypes types)
    {
        if (context.Operation is not ICatchClauseOperation { Filter: { } filter } clause || !types.IsGeneral(clause.ExceptionType) || !OnlyExcludes(filter) || FunctionBody.GetOperations(clause.Handler).Any(static operation => operation is IThrowOperation))
            return;

        context.ReportDiagnostic(Diagnostic.Create(Rule, filter.Syntax.GetLocation()));
    }

    private static bool OnlyExcludes(IOperation condition)
        => FunctionBody.RemoveConversions(condition) switch
        {
            IBinaryOperation { OperatorKind: BinaryOperatorKind.ConditionalAnd } both => OnlyExcludes(both.LeftOperand) && OnlyExcludes(both.RightOperand),
            IUnaryOperation { OperatorKind: UnaryOperatorKind.Not } negated => OnlyNames(FunctionBody.RemoveConversions(negated.Operand)),
            IIsPatternOperation match => OnlyExcludes(match.Pattern),
            _ => false
        };

    private static bool OnlyExcludes(IPatternOperation pattern)
        => pattern switch
        {
            INegatedPatternOperation negated => OnlyNames(negated.Pattern),
            IBinaryPatternOperation { OperatorKind: BinaryOperatorKind.And } both => OnlyExcludes(both.LeftPattern) && OnlyExcludes(both.RightPattern),
            _ => false
        };

    private static bool OnlyNames(IOperation condition)
        => condition switch
        {
            IIsTypeOperation => true,
            IIsPatternOperation match => OnlyNames(match.Pattern),
            IBinaryOperation { OperatorKind: BinaryOperatorKind.ConditionalOr } either => OnlyNames(FunctionBody.RemoveConversions(either.LeftOperand)) && OnlyNames(FunctionBody.RemoveConversions(either.RightOperand)),
            _ => false
        };

    private static bool OnlyNames(IPatternOperation pattern)
        => pattern switch
        {
            ITypePatternOperation or IDeclarationPatternOperation => true,
            IBinaryPatternOperation { OperatorKind: BinaryOperatorKind.Or } either => OnlyNames(either.LeftPattern) && OnlyNames(either.RightPattern),
            _ => false
        };
}
