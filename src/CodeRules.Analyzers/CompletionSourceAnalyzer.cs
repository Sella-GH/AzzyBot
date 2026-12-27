using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0019: reports a <c language="csharp">TaskCompletionSource</c> that is created without <c language="csharp">RunContinuationsAsynchronously</c>.
/// </summary>
/// <remarks>
/// Skipped: options that are no constant, because only the caller knows them.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class CompletionSourceAnalyzer : DiagnosticAnalyzer
{
    /// <summary>
    /// The number of <c language="csharp">RunContinuationsAsynchronously</c>, because the constant of an enum arrives as its number.
    /// </summary>
    private const int RequiredOption = 64;

    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.CompletionSource,
        "TaskCompletionSource without its option",
        "Create the source with 'TaskCreationOptions.RunContinuationsAsynchronously'",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "Without the option the code after the await runs inside the call that completes the task and blocks it."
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
        INamedTypeSymbol? plain = context.Compilation.GetTypeByMetadataName("System.Threading.Tasks.TaskCompletionSource");
        INamedTypeSymbol? generic = context.Compilation.GetTypeByMetadataName("System.Threading.Tasks.TaskCompletionSource`1");

        context.RegisterOperationAction(operationContext => AnalyzeCreation(in operationContext, plain, generic), OperationKind.ObjectCreation);
    }

    private static void AnalyzeCreation(in OperationAnalysisContext context, INamedTypeSymbol? plain, INamedTypeSymbol? generic)
    {
        if (context.Operation is not IObjectCreationOperation creation || creation.Type?.OriginalDefinition is not { } type)
            return;

        if ((SymbolEqualityComparer.Default.Equals(type, plain) || SymbolEqualityComparer.Default.Equals(type, generic)) && LacksOption(creation))
            context.ReportDiagnostic(Diagnostic.Create(Rule, creation.Syntax.GetLocation()));
    }

    private static bool LacksOption(IObjectCreationOperation creation)
    {
        IArgumentOperation? options = creation.Arguments.FirstOrDefault(static argument => argument.Parameter?.Type.TypeKind is TypeKind.Enum);

        return options is null || (options.Value.ConstantValue is { HasValue: true, Value: int value } && (value & RequiredOption) is 0);
    }
}
