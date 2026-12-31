using System;
using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.Diagnostics;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0029: reports an extension method with a <see langword="this"/> parameter, which an <c language="csharp">extension</c> block replaces.
/// </summary>
/// <remarks>
/// Skipped: a method with <c language="csharp">[LoggerMessage]</c>, because its generator reads only this form, and every language version before C# 14, which has no such block.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class ExtensionMethodAnalyzer : DiagnosticAnalyzer
{
    private const string LoggerMessageName = "Microsoft.Extensions.Logging.LoggerMessageAttribute";

    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.ExtensionMethod,
        "Extension method outside an extension block",
        "Move '{0}' into an 'extension' block",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "An extension block declares the receiver once for all its members, and the callers stay the same."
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
        if (context.Compilation is CSharpCompilation { LanguageVersion: >= LanguageVersion.CSharp14 })
            context.RegisterSymbolAction(AnalyzeMethod, SymbolKind.Method);
    }

    private static void AnalyzeMethod(SymbolAnalysisContext context)
    {
        // The implementing part of a partial method repeats the parameters of the defining part, which is reported.
        if (context.Symbol is IMethodSymbol { IsExtensionMethod: true, IsImplicitlyDeclared: false, PartialDefinitionPart: null } method && !method.GetAttributes().Any(IsLoggerMessage))
            context.ReportDiagnostic(Diagnostic.Create(Rule, method.Locations[0], method.Name));
    }

    private static bool IsLoggerMessage(AttributeData attribute)
        => string.Equals(attribute.AttributeClass?.ToDisplayString(), LoggerMessageName, StringComparison.Ordinal);
}
