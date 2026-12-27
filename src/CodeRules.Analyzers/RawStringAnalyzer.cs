using System.Collections.Generic;
using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Diagnostics;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0024: reports a string that a raw string literal shows as it is: one with the escape of a quote or a backslash, and a verbatim one with a backslash, a quote or a line break.
/// </summary>
/// <remarks>
/// It reads ordinary, UTF-8 and interpolated strings, and of an interpolated one its own texts and formats, because a string inside a hole is judged on its own.
/// Skipped: a string on one line that starts or ends with a quote, which a raw literal can show only on three lines, a string with the escape of a control character, which stays an ordinary literal, a verbatim string that needs no <c language="csharp">@</c>, which another rule reports, and every language version before C# 11, which has no raw string literals.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class RawStringAnalyzer : DiagnosticAnalyzer
{
    private const string ControlEscapes = "nrt0uUxabfve";

    private static readonly char[] LineBreaks = ['\r', '\n'];
    private static readonly char[] VerbatimCharacters = ['\\', '"', .. LineBreaks];

    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.RawString,
        "Escaped or verbatim string",
        "Write this string as a raw string literal",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "A raw string literal looks like its result, without an escape and without a doubled quote."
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
        // The same source may build with an older compiler, which has no raw string literals.
        if (context.Compilation is not CSharpCompilation { LanguageVersion: >= LanguageVersion.CSharp11 })
            return;

        context.RegisterSyntaxNodeAction(AnalyzeLiteral, SyntaxKind.StringLiteralExpression, SyntaxKind.Utf8StringLiteralExpression);
        context.RegisterSyntaxNodeAction(AnalyzeInterpolation, SyntaxKind.InterpolatedStringExpression);
    }

    private static void AnalyzeLiteral(SyntaxNodeAnalysisContext context)
    {
        if (context.Node is not LiteralExpressionSyntax literal)
            return;

        // A raw string literal has a token kind of its own.
        SyntaxToken token = literal.Token;
        if (!token.IsKind(SyntaxKind.StringLiteralToken) && !token.IsKind(SyntaxKind.Utf8StringLiteralToken))
            return;

        Analyze(in context, [token], token.Text is ['@', ..], HasQuoteAtEdge(in token, in token));
    }

    private static void AnalyzeInterpolation(SyntaxNodeAnalysisContext context)
    {
        if (context.Node is not InterpolatedStringExpressionSyntax interpolation)
            return;

        bool isVerbatim = interpolation.StringStartToken.IsKind(SyntaxKind.InterpolatedVerbatimStringStartToken);
        if (!isVerbatim && !interpolation.StringStartToken.IsKind(SyntaxKind.InterpolatedStringStartToken))
            return;

        // A value at the edge separates the quotes of the literal from the text.
        SyntaxToken first = (interpolation.Contents.FirstOrDefault() as InterpolatedStringTextSyntax)?.TextToken ?? default;
        SyntaxToken last = (interpolation.Contents.LastOrDefault() as InterpolatedStringTextSyntax)?.TextToken ?? default;

        Analyze(in context, [.. interpolation.Contents.SelectMany(GetOwnTexts)], isVerbatim, HasQuoteAtEdge(in first, in last));
    }

    private static IEnumerable<SyntaxToken> GetOwnTexts(InterpolatedStringContentSyntax content)
        => content switch
        {
            InterpolatedStringTextSyntax text => [text.TextToken],
            InterpolationSyntax { FormatClause: { } format } => [format.FormatStringToken],
            _ => []
        };

    private static bool HasQuoteAtEdge(in SyntaxToken first, in SyntaxToken last)
        => first.ValueText is ['"', ..] || last.ValueText is [.., '"'];

    private static void Analyze(in SyntaxNodeAnalysisContext context, SyntaxToken[] texts, bool isVerbatim, bool hasQuoteAtEdge)
    {
        // Next to a quote of the text the quotes of a raw literal would grow in number, and the text would lose its own without an error.
        if (hasQuoteAtEdge && !texts.Any(static text => text.ValueText.IndexOfAny(LineBreaks) is >= 0))
            return;

        bool isClearerAsRaw = (isVerbatim)
            ? texts.Any(static text => text.ValueText.IndexOfAny(VerbatimCharacters) is >= 0)
            : HasOnlyQuoteAndBackslashEscapes(texts);

        if (isClearerAsRaw)
            context.ReportDiagnostic(Diagnostic.Create(Rule, context.Node.GetLocation()));
    }

    private static bool HasOnlyQuoteAndBackslashEscapes(SyntaxToken[] texts)
    {
        bool isFound = false;
        foreach (string written in texts.Select(static text => text.Text))
        {
            // A step of two passes the escaped character, which may be a backslash itself.
            for (int index = written.IndexOf('\\'); index is >= 0 && index + 1 < written.Length; index = written.IndexOf('\\', index + 2))
            {
                char escaped = written[index + 1];
                if (ControlEscapes.IndexOf(escaped) is >= 0)
                    return false;

                isFound |= escaped is '"' or '\\';
            }
        }

        return isFound;
    }
}
