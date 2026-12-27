using System;
using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Diagnostics;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0021: reports a trim or AOT warning (<c language="csharp">IL2xxx</c>, <c language="csharp">IL3xxx</c>) that a <c language="csharp">SuppressMessage</c> or a <c language="csharp">#pragma</c> silences, because only the build sees these.
/// </summary>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class TrimSuppressionAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.TrimSuppression,
        "Suppression that the publish does not see",
        "Suppress '{0}' with 'UnconditionalSuppressMessage', the publish does not see this form",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "The trimmer reads the compiled file, where neither a SuppressMessage nor a pragma remains, so the warning comes back in the publish."
    );

    /// <inheritdoc/>
    public override ImmutableArray<DiagnosticDescriptor> SupportedDiagnostics
        => [Rule];

    /// <inheritdoc/>
    public override void Initialize(AnalysisContext context)
    {
        context.ConfigureGeneratedCodeAnalysis(GeneratedCodeAnalysisFlags.None);
        context.EnableConcurrentExecution();
        context.RegisterSyntaxNodeAction(AnalyzeDirectives, SyntaxKind.CompilationUnit);
        context.RegisterCompilationStartAction(OnCompilationStart);
    }

    private static void OnCompilationStart(CompilationStartAnalysisContext context)
    {
        if (context.Compilation.GetTypeByMetadataName("System.Diagnostics.CodeAnalysis.SuppressMessageAttribute") is { } suppression)
            context.RegisterSyntaxNodeAction(nodeContext => AnalyzeAttribute(in nodeContext, suppression), SyntaxKind.Attribute);
    }

    private static void AnalyzeDirectives(SyntaxNodeAnalysisContext context)
    {
        for (DirectiveTriviaSyntax? directive = context.Node.GetFirstDirective(); directive is not null; directive = directive.GetNextDirective())
        {
            if (directive is not PragmaWarningDirectiveTriviaSyntax pragma || !pragma.DisableOrRestoreKeyword.IsKind(SyntaxKind.DisableKeyword))
                continue;

            foreach (ExpressionSyntax code in pragma.ErrorCodes.Where(static code => IsTrimWarning(code.ToString())))
            {
                context.ReportDiagnostic(Diagnostic.Create(Rule, code.GetLocation(), code));
            }
        }
    }

    private static void AnalyzeAttribute(in SyntaxNodeAnalysisContext context, INamedTypeSymbol suppression)
    {
        if (context.Node is not AttributeSyntax { ArgumentList.Arguments: [_, { } check, ..] } attribute || !SymbolEqualityComparer.Default.Equals(context.SemanticModel.GetSymbolInfo(attribute, context.CancellationToken).Symbol?.ContainingType, suppression))
            return;

        if (context.SemanticModel.GetConstantValue(check.Expression, context.CancellationToken) is { HasValue: true, Value: string id } && IsTrimWarning(id))
            context.ReportDiagnostic(Diagnostic.Create(Rule, attribute.GetLocation(), id.Split(':')[0]));
    }

    /// <summary>
    /// Gets whether the text is or begins with the identifier of a trim or AOT warning, such as <c language="csharp">IL2026</c>.
    /// </summary>
    private static bool IsTrimWarning(string id)
        => id.Length is >= 6 && (id.StartsWith("IL2", StringComparison.Ordinal) || id.StartsWith("IL3", StringComparison.Ordinal)) && id.Skip(3).Take(3).All(char.IsDigit);
}
