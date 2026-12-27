using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0015: reports <c language="csharp">Dispose(bool)</c> and <c language="csharp">GC.SuppressFinalize</c> in a sealed class, because the dispose pattern exists for finalizers and derived classes and such a class has neither.
/// </summary>
/// <remarks>
/// Skipped: an override and an implementation of an interface, whose signature another type dictates, a call in a class that has or inherits a finalizer, and a call for another object, which can have one.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class SealedDisposeAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.SealedDispose,
        "Dispose pattern in a sealed class",
        "'{0}' is sealed and needs no '{1}', a plain 'Dispose' is enough",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "The pattern gives a derived class a place for its own clean-up and keeps a finalizer from running twice. A sealed class without a finalizer needs neither."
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
        context.RegisterSymbolAction(AnalyzeMethod, SymbolKind.Method);

        if (context.Compilation.GetTypeByMetadataName("System.GC") is { } collector)
            context.RegisterOperationAction(operationContext => AnalyzeCall(in operationContext, collector), OperationKind.Invocation);
    }

    private static void AnalyzeMethod(SymbolAnalysisContext context)
    {
        if (context.Symbol is not IMethodSymbol { Name: "Dispose", IsStatic: false, IsOverride: false, Parameters: [{ Type.SpecialType: SpecialType.System_Boolean }] } method || !IsSealedClass(method.ContainingType) || ExposureHelper.IsDictatedByContract(method))
            return;

        context.ReportDiagnostic(Diagnostic.Create(Rule, method.Locations[0], method.ContainingType.Name, "Dispose(bool)"));
    }

    private static void AnalyzeCall(in OperationAnalysisContext context, INamedTypeSymbol collector)
    {
        INamedTypeSymbol type = context.ContainingSymbol.ContainingType;
        if (context.Operation is not IInvocationOperation { TargetMethod.Name: "SuppressFinalize" } call || !SymbolEqualityComparer.Default.Equals(call.TargetMethod.ContainingType, collector) || !IsForThisInstance(call) || !IsSealedClass(type) || HasFinalizer(type))
            return;

        context.ReportDiagnostic(Diagnostic.Create(Rule, call.Syntax.GetLocation(), type.Name, "GC.SuppressFinalize"));
    }

    private static bool IsForThisInstance(IInvocationOperation call)
        => call.Arguments is [{ Value: { } value }] && FunctionBody.RemoveConversions(value) is IInstanceReferenceOperation;

    private static bool IsSealedClass(INamedTypeSymbol? type)
        => type is { TypeKind: TypeKind.Class, IsSealed: true };

    private static bool HasFinalizer(INamedTypeSymbol type)
    {
        for (INamedTypeSymbol? current = type; current is { SpecialType: not SpecialType.System_Object }; current = current.BaseType)
        {
            if (current.GetMembers(WellKnownMemberNames.DestructorName).OfType<IMethodSymbol>().Any(static method => method.Parameters.IsEmpty))
                return true;
        }

        return false;
    }
}
