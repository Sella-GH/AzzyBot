using System;
using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Diagnostics;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0025: reports a method or a constructor that other types see with two or more <see langword="bool"/> parameters, because a call does not say what its values mean.
/// </summary>
/// <remarks>
/// A <c language="csharp">bool?</c> counts too, and a parameter by reference does not.
/// Skipped: test projects (<c language="xml">IsTestProject</c>), what a base type or an interface dictates, operators, native methods, lambdas, local functions, and a constructor in which every such parameter has a property of the same name.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class BooleanParametersAnalyzer : DiagnosticAnalyzer
{
    private const string LibraryImportName = "System.Runtime.InteropServices.LibraryImportAttribute";

    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.BooleanParameters,
        "Several bool parameters",
        "'{0}' has more than one bool parameter, use enums or a record with named properties",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "A call with two bool values does not say what they mean, and two swapped values compile."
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

        context.RegisterSymbolAction(AnalyzeMethod, SymbolKind.Method);
    }

    private static void AnalyzeMethod(SymbolAnalysisContext context)
    {
        // Operators, lambdas and local functions have other kinds, and the defining part of a partial method is the one to report.
        if (context.Symbol is not IMethodSymbol { MethodKind: MethodKind.Ordinary or MethodKind.Constructor, PartialDefinitionPart: null } method)
            return;

        ImmutableArray<IParameterSymbol> booleans = [.. method.Parameters.Where(IsBooleanValue)];
        if (booleans.Length is < 2 || !ExposureHelper.IsExposed(method) || ExposureHelper.IsDictatedByContract(method) || IsNative(method) || FillsProperties(method, in booleans))
            return;

        string name = (method.MethodKind is MethodKind.Constructor) ? method.ContainingType.Name : method.Name;

        context.ReportDiagnostic(Diagnostic.Create(Rule, method.Locations[0], name));
    }

    private static bool IsBooleanValue(IParameterSymbol parameter)
    {
        if (parameter.RefKind is not RefKind.None)
            return false;

        ITypeSymbol type = (parameter.Type is INamedTypeSymbol { OriginalDefinition.SpecialType: SpecialType.System_Nullable_T } nullable)
            ? nullable.TypeArguments[0]
            : parameter.Type;

        return type.SpecialType is SpecialType.System_Boolean;
    }

    /// <summary>
    /// Gets whether the signature mirrors a native function.
    /// </summary>
    private static bool IsNative(IMethodSymbol method)
        => method.IsExtern
            || method.PartialImplementationPart is { IsExtern: true }
            || method.GetAttributes().Any(static attribute => string.Equals(attribute.AttributeClass?.ToDisplayString(), LibraryImportName, StringComparison.Ordinal));

    /// <summary>
    /// Gets whether a constructor takes the values of properties, whose names a caller knows.
    /// </summary>
    private static bool FillsProperties(IMethodSymbol method, in ImmutableArray<IParameterSymbol> booleans)
        => method.MethodKind is MethodKind.Constructor && booleans.All(parameter => HasProperty(method.ContainingType, parameter.Name));

    private static bool HasProperty(INamedTypeSymbol type, string name)
    {
        for (INamedTypeSymbol? current = type; current is not null; current = current.BaseType)
        {
            if (current.GetMembers().Any(member => member is IPropertySymbol { IsStatic: false } && string.Equals(member.Name, name, StringComparison.OrdinalIgnoreCase)))
                return true;
        }

        return false;
    }
}
