using System;
using System.Collections.Immutable;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0026: reports a test class of xunit that changes the current directory, an environment variable or the default culture while other tests run, because they see the change too.
/// </summary>
/// <remarks>
/// Skipped: a class in a collection whose definition sets <c language="csharp">DisableParallelization</c>, an assembly whose <c language="csharp">CollectionBehavior</c> sets <c language="csharp">DisableTestParallelization</c>, and a class without a test, such as a fixture, whose users the rule does not know.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class ProcessStateAnalyzer : DiagnosticAnalyzer
{
    private static readonly ImmutableHashSet<string> ProcessMembers = ImmutableHashSet.Create
    (
        StringComparer.Ordinal,
        "Environment.CurrentDirectory",
        "Environment.SetEnvironmentVariable",
        "Directory.SetCurrentDirectory",
        "CultureInfo.DefaultThreadCurrentCulture",
        "CultureInfo.DefaultThreadCurrentUICulture"
    );

    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.ProcessState,
        "State of the process in a test",
        "'{0}' changes the state of the whole process, put '{1}' into a collection with 'DisableParallelization' and restore the value",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "Tests run in parallel, so another test sees the change and fails by chance."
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
        if (context.Compilation.GetTypeByMetadataName("Xunit.FactAttribute") is null)
            return;

        TestCollections collections = new(context.Compilation);

        context.RegisterOperationAction(operationContext => AnalyzeAssignment(in operationContext, collections), OperationKind.SimpleAssignment);
        context.RegisterOperationAction(operationContext => AnalyzeCall(in operationContext, collections), OperationKind.Invocation);
    }

    private static void AnalyzeAssignment(in OperationAnalysisContext context, TestCollections collections)
    {
        if (context.Operation is ISimpleAssignmentOperation { Target: IPropertyReferenceOperation { Property: { IsStatic: true } property } } && ProcessMembers.Contains(GetName(property)))
            Report(in context, property, collections);
    }

    private static void AnalyzeCall(in OperationAnalysisContext context, TestCollections collections)
    {
        if (context.Operation is IInvocationOperation { TargetMethod: { IsStatic: true } method } && ProcessMembers.Contains(GetName(method)))
            Report(in context, method, collections);
    }

    private static void Report(in OperationAnalysisContext context, ISymbol member, TestCollections collections)
    {
        INamedTypeSymbol type = context.ContainingSymbol.ContainingType;
        if (TestTypes.IsTestClass(type) && !collections.RunsAlone(type))
            context.ReportDiagnostic(Diagnostic.Create(Rule, context.Operation.Syntax.GetLocation(), GetName(member), type.Name));
    }

    private static string GetName(ISymbol member)
        => $"{member.ContainingType.Name}.{member.Name}";
}
