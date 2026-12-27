using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Diagnostics;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0016: reports an exception type that adds a property and does not override <c language="csharp">ToString()</c>, because a log shows what that method returns.
/// </summary>
/// <remarks>
/// Skipped: a property that is private, static, an override or an explicit implementation of an interface.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class ExceptionTextAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.ExceptionText,
        "Exception with a property and without ToString",
        "'{0}' adds '{1}' and does not override 'ToString()', return the added properties there",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "A log shows what ToString() returns, so a property that is missing there is lost with the failure that it explains."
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

        context.RegisterSymbolAction(symbolContext => AnalyzeType(in symbolContext, types), SymbolKind.NamedType);
    }

    private static void AnalyzeType(in SymbolAnalysisContext context, ExceptionTypes types)
    {
        if (context.Symbol is not INamedTypeSymbol { TypeKind: TypeKind.Class } type || !types.IsException(type) || type.GetMembers(nameof(ToString)).OfType<IMethodSymbol>().Any(static method => method is { IsOverride: true, Parameters.IsEmpty: true }))
            return;

        IPropertySymbol? added = type
            .GetMembers()
            .OfType<IPropertySymbol>()
            .FirstOrDefault(static property => property is { IsStatic: false, IsOverride: false, DeclaredAccessibility: not Accessibility.Private, ExplicitInterfaceImplementations.IsEmpty: true });

        if (added is not null)
            context.ReportDiagnostic(Diagnostic.Create(Rule, type.Locations[0], type.Name, added.Name));
    }
}
