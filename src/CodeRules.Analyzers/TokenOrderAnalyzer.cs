using System;
using System.Collections.Generic;
using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Diagnostics;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0011: reports a method or constructor whose <see cref="System.Threading.CancellationToken"/> is not the last parameter, except for an <see cref="IProgress{T}"/> after it, and a progress in front of the token.
/// </summary>
/// <remarks>
/// Skipped: signatures that an override or an interface dictates, and a token that an extension method extends.
/// These parameters may follow the token, because the language or a convention puts them last: <see langword="params"/>, one by reference such as <see langword="out"/>, and one that the compiler fills with facts about the caller.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class TokenOrderAnalyzer : DiagnosticAnalyzer
{
    private const string CallerAttributePrefix = "Caller";
    private const string CompilerServices = "System.Runtime.CompilerServices";

    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.TokenOrder,
        "Order of token and progress",
        "The parameters of '{0}' end with the token and after it the progress, so '{1}' is in the wrong place",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "One fixed order lets a reader find the token and the progress without looking: first what the method works with, then the token, then the progress."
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
        INamedTypeSymbol? token = context.Compilation.GetTypeByMetadataName("System.Threading.CancellationToken");
        INamedTypeSymbol? progress = context.Compilation.GetTypeByMetadataName("System.IProgress`1");
        if (token is null || progress is null)
            return;

        context.RegisterSymbolAction(symbolContext => AnalyzeMethod(in symbolContext, token, progress), SymbolKind.Method);
    }

    private static void AnalyzeMethod(in SymbolAnalysisContext context, INamedTypeSymbol tokenType, INamedTypeSymbol progressType)
    {
        // The implementing part of a partial method repeats the parameters of the defining part, which is reported.
        if (context.Symbol is not IMethodSymbol { MethodKind: MethodKind.Ordinary or MethodKind.Constructor, PartialDefinitionPart: null } method || ExposureHelper.IsDictatedByContract(method))
            return;

        IEnumerable<IParameterSymbol> own = (method.IsExtensionMethod) ? method.Parameters.Skip(1) : method.Parameters;
        IReadOnlyList<IParameterSymbol> parameters = [.. own.Where(static parameter => !MayFollowToken(parameter))];
        IParameterSymbol? misplaced = FindMisplaced(parameters, tokenType, progressType);
        if (misplaced is null)
            return;

        string name = (method.MethodKind is MethodKind.Constructor) ? method.ContainingType.Name : method.Name;
        context.ReportDiagnostic(Diagnostic.Create(Rule, misplaced.Locations[0], name, misplaced.Name));
    }

    private static IParameterSymbol? FindMisplaced(IReadOnlyList<IParameterSymbol> parameters, INamedTypeSymbol tokenType, INamedTypeSymbol progressType)
    {
        bool tokenFollows = false;
        bool otherFollows = false;
        IParameterSymbol? misplaced = null;

        // From the end, so that each parameter knows what follows it.
        for (int i = parameters.Count - 1; i is >= 0; i--)
        {
            IParameterSymbol parameter = parameters[i];
            if (SymbolEqualityComparer.Default.Equals(parameter.Type, tokenType))
            {
                if (otherFollows)
                    misplaced = parameter;

                tokenFollows = true;
            }
            else if (IsProgress(parameter.Type, progressType))
            {
                if (tokenFollows)
                    misplaced = parameter;
            }
            else
            {
                otherFollows = true;
            }
        }

        return misplaced;
    }

    private static bool IsProgress(ITypeSymbol type, INamedTypeSymbol progressType)
        => SymbolEqualityComparer.Default.Equals(type.OriginalDefinition, progressType)
            || type.AllInterfaces.Any(contract => SymbolEqualityComparer.Default.Equals(contract.OriginalDefinition, progressType));

    private static bool MayFollowToken(IParameterSymbol parameter)
        => parameter.IsParams || parameter.RefKind is not RefKind.None || parameter.GetAttributes().Any(static attribute => IsCallerInformation(attribute.AttributeClass));

    private static bool IsCallerInformation(INamedTypeSymbol? attribute)
        => attribute?.Name.StartsWith(CallerAttributePrefix, StringComparison.Ordinal) is true
            && string.Equals(attribute.ContainingNamespace.ToDisplayString(), CompilerServices, StringComparison.Ordinal);
}
