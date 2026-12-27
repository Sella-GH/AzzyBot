using System.Collections.Immutable;
using System.Globalization;
using System.Threading;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Diagnostics;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0022: reports a <see langword="stackalloc"/> of more than 1024 bytes, and one whose length no limit bounds, because a full stack ends the process.
/// </summary>
/// <remarks>
/// What a limit is, <see cref="LengthLimits"/> says.
/// An element whose size only the runtime knows counts as one byte.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class StackAllocationAnalyzer : DiagnosticAnalyzer
{
    private const long MaximumBytes = 1024;

    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.StackAllocation,
        "Large or unlimited stackalloc",
        "{0}, use a buffer of 'ArrayPool' above 1024 bytes",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "A full stack ends the process and no catch helps, so one stackalloc takes at most 1024 bytes, and a length from a variable is compared with a constant first."
    );

    /// <inheritdoc/>
    public override ImmutableArray<DiagnosticDescriptor> SupportedDiagnostics
        => [Rule];

    /// <inheritdoc/>
    public override void Initialize(AnalysisContext context)
    {
        context.ConfigureGeneratedCodeAnalysis(GeneratedCodeAnalysisFlags.None);
        context.EnableConcurrentExecution();
        context.RegisterSyntaxNodeAction(AnalyzeAllocation, SyntaxKind.StackAllocArrayCreationExpression, SyntaxKind.ImplicitStackAllocArrayCreationExpression);
    }

    private static void AnalyzeAllocation(SyntaxNodeAnalysisContext context)
    {
        if (context.Node is not ExpressionSyntax allocation)
            return;

        SemanticModel model = context.SemanticModel;
        ExpressionSyntax? length = GetLength(allocation);

        if (length is not null && !model.GetConstantValue(length, context.CancellationToken).HasValue)
        {
            if (!new LengthLimits(model, allocation, context.CancellationToken).HasLimit(length))
                context.ReportDiagnostic(Diagnostic.Create(Rule, allocation.GetLocation(), "Nothing compares this length with a constant first"));

            return;
        }

        long bytes = GetBytes(allocation, model, context.CancellationToken);

        if (bytes is > MaximumBytes)
            context.ReportDiagnostic(Diagnostic.Create(Rule, allocation.GetLocation(), $"This takes {bytes.ToString(CultureInfo.InvariantCulture)} bytes of the stack"));
    }

    private static long GetBytes(ExpressionSyntax allocation, SemanticModel model, CancellationToken cancellationToken)
    {
        long? count = (GetLength(allocation) is { } length)
            ? LengthLimits.GetConstant(model, length, cancellationToken) as int?
            : GetInitializer(allocation)?.Expressions.Count;

        return count.GetValueOrDefault() * GetElementSize(allocation, model, cancellationToken);
    }

    private static int GetElementSize(ExpressionSyntax allocation, SemanticModel model, CancellationToken cancellationToken)
    {
        TypeInfo types = model.GetTypeInfo(allocation, cancellationToken);

        return GetSize(GetElement(types.Type ?? types.ConvertedType));
    }

    private static ITypeSymbol? GetElement(ITypeSymbol? buffer)
        => buffer switch
        {
            IPointerTypeSymbol pointer => pointer.PointedAtType,
            INamedTypeSymbol { TypeArguments: [{ } element] } => element,
            _ => null
        };

    private static int GetSize(ITypeSymbol? type)
        => type switch
        {
            IPointerTypeSymbol or IFunctionPointerTypeSymbol => 8,
            INamedTypeSymbol { EnumUnderlyingType: { } underlying } => GetSize(underlying),
            { SpecialType: SpecialType.System_Char or SpecialType.System_Int16 or SpecialType.System_UInt16 } => 2,
            { SpecialType: SpecialType.System_Int32 or SpecialType.System_UInt32 or SpecialType.System_Single } => 4,
            { SpecialType: SpecialType.System_Int64 or SpecialType.System_UInt64 or SpecialType.System_Double or SpecialType.System_IntPtr or SpecialType.System_UIntPtr or SpecialType.System_DateTime } => 8,
            { SpecialType: SpecialType.System_Decimal } => 16,
            _ => 1
        };

    private static ExpressionSyntax? GetLength(ExpressionSyntax allocation)
        => (allocation is StackAllocArrayCreationExpressionSyntax { Type: ArrayTypeSyntax { RankSpecifiers: [{ Sizes: [not OmittedArraySizeExpressionSyntax and { } length] }, ..] } })
            ? length
            : null;

    private static InitializerExpressionSyntax? GetInitializer(ExpressionSyntax allocation)
        => allocation switch
        {
            StackAllocArrayCreationExpressionSyntax creation => creation.Initializer,
            ImplicitStackAllocArrayCreationExpressionSyntax creation => creation.Initializer,
            _ => null
        };
}
