using System;
using System.Collections.Generic;
using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Text;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0023: reports a comment behind code, a <c language="csharp">/* */</c> comment, and a comment that does not begin with a capital or does not end with a full stop.
/// </summary>
/// <remarks>
/// It reads the comments that <see cref="SourceComments.Read"/> gives, so documentation comments, comments in directive lines and comments that a tool reads are not among them.
/// Skipped: a comment without a letter and commented-out code, whose last line ends with a semicolon or a brace.
/// A comment behind code and a <c language="csharp">/* */</c> comment get only the finding of their place.
/// The end may also be <c language="csharp">!</c>, <c language="csharp">?</c> or a colon, and is not checked when the comment ends with an address.
/// A lower-case start is allowed for an identifier.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class CommentFormAnalyzer : DiagnosticAnalyzer
{
    private const string OnOwnLine = "on a line of its own above the code";
    private const string WithSlashes = "with '//' instead of '/* */'";
    private const string WithCapital = "with a capital at its start";
    private const string WithFullStop = "with a full stop at its end";
    private const string IdentifierCharacters = "_.()[]{}<>`";

    private static readonly char[] WordEnds = [' ', '\t', '\r', '\n'];
    private static readonly char[] Punctuation = ['.', ',', ':', ';', '!', '?'];
    private static readonly char[] Closers = [')', ']', '}', '"', '\'', '’', '”'];
    private static readonly string[] AddressSchemes = ["http://", "https://"];

    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.CommentForm,
        "Comment form",
        "Write the comment {0}",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "A comment is a line of its own above what it explains, begins with a capital and ends with a full stop."
    );

    /// <inheritdoc/>
    public override ImmutableArray<DiagnosticDescriptor> SupportedDiagnostics
        => [Rule];

    /// <inheritdoc/>
    public override void Initialize(AnalysisContext context)
    {
        context.ConfigureGeneratedCodeAnalysis(GeneratedCodeAnalysisFlags.None);
        context.EnableConcurrentExecution();
        context.RegisterSyntaxTreeAction(AnalyzeTree);
    }

    private static void AnalyzeTree(SyntaxTreeAnalysisContext context)
    {
#pragma warning disable MA0045 // The callback of an analyser is synchronous, and the tree and the text of a parsed file are in memory (2026-12-25).
        SyntaxNode root = context.Tree.GetRoot(context.CancellationToken);
        SourceText text = context.Tree.GetText(context.CancellationToken);
#pragma warning restore MA0045
        Lazy<HashSet<string>> identifiers = new(() => GetIdentifiers(root), isThreadSafe: false);

        foreach (IReadOnlyList<SyntaxTrivia> comment in SourceComments.Read(root, text))
        {
            AnalyzeComment(in context, comment, text, identifiers);
        }
    }

    private static void AnalyzeComment(in SyntaxTreeAnalysisContext context, IReadOnlyList<SyntaxTrivia> comment, SourceText text, Lazy<HashSet<string>> identifiers)
    {
        string content = string.Join("\n", comment.Select(static line => SourceComments.GetContent(in line))).Trim();

        // Commented-out code ends like a statement or a block, and another rule reports it.
        if (!content.Any(char.IsLetter) || content[^1] is ';' or '{' or '}')
            return;

        SyntaxTrivia first = comment[0];
        if (first.IsKind(SyntaxKind.MultiLineCommentTrivia))
        {
            Report(in context, in first, WithSlashes);

            return;
        }

        if (!SourceComments.IsAlone(in first, text))
        {
            Report(in context, in first, OnOwnLine);

            return;
        }

        // A finding stands at the line that has the text, not at an empty line above or below it.
        if (char.IsLower(content[0]) && !IsIdentifier(content.Split(WordEnds, 2)[0], identifiers))
        {
            SyntaxTrivia start = comment.First(HasText);
            Report(in context, in start, WithCapital);
        }

        if (HasEnd(content))
            return;

        SyntaxTrivia last = comment.Last(HasText);
        Report(in context, in last, WithFullStop);
    }

    private static bool HasText(SyntaxTrivia line)
        => SourceComments.GetContent(in line).Length is > 0;

    private static void Report(in SyntaxTreeAnalysisContext context, in SyntaxTrivia comment, string form)
        => context.ReportDiagnostic(Diagnostic.Create(Rule, comment.GetLocation(), form));

    private static bool IsIdentifier(string firstWord, Lazy<HashSet<string>> identifiers)
    {
        // The punctuation behind a word belongs to the sentence, so a dot there makes no identifier.
        string word = firstWord.TrimEnd(Punctuation);

        return word.Any(static character => char.IsUpper(character) || char.IsDigit(character) || IdentifierCharacters.IndexOf(character) is >= 0)
            || identifiers.Value.Contains(word);
    }

    private static HashSet<string> GetIdentifiers(SyntaxNode root)
        => new(root.DescendantTokens().Where(static token => token.IsKind(SyntaxKind.IdentifierToken)).Select(static token => token.ValueText), StringComparer.Ordinal);

    private static bool HasEnd(string content)
    {
        if (content.TrimEnd(Closers) is [.., '.' or '!' or '?' or ':'])
            return true;

        // A full stop behind an address would become a part of it.
        string lastWord = content[(content.LastIndexOfAny(WordEnds) + 1)..];

        return AddressSchemes.Any(scheme => lastWord.IndexOf(scheme, StringComparison.OrdinalIgnoreCase) is >= 0);
    }
}
