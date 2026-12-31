using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Diagnostics;

using Xunit;

namespace CodeRules.Analyzers.Tests;

/// <summary>
/// Checks what every rule of the project must carry, whatever it reports.
/// </summary>
public sealed class DiagnosticContractTests
{
    [Fact]
    public void EveryDescriptorIsAnEnabledWarningOfTheCategoryWithoutAHelpLink()
    {
        List<DiagnosticDescriptor> descriptors = [.. AnalyzerRunner.GetAnalyzers().SelectMany(static analyzer => analyzer.SupportedDiagnostics)];

        Assert.NotEmpty(descriptors);

        Assert.All
        (
            descriptors,
            static descriptor =>
            {
                Assert.Equal(DiagnosticIds.Category, descriptor.Category);
                Assert.Equal(DiagnosticSeverity.Warning, descriptor.DefaultSeverity);
                Assert.True(descriptor.IsEnabledByDefault);
                Assert.Empty(descriptor.HelpLinkUri);
            }
        );
    }

    [Fact]
    public void EveryIdOfDiagnosticIdsBelongsToExactlyOneDescriptor()
    {
        List<string> reported = [.. AnalyzerRunner.GetAnalyzers().SelectMany(static analyzer => analyzer.SupportedDiagnostics).Select(static descriptor => descriptor.Id)];

        Assert.Equal(GetIdsOfDiagnosticIds().Order(StringComparer.Ordinal), reported.Order(StringComparer.Ordinal));
    }

    [Fact]
    public void EveryRuleHasAnAnalyzerClassNamedInItsReleaseEntry()
    {
        string releaseNotes = ReadReleaseNotes();

        IEnumerable<string> entries = AnalyzerRunner.GetAnalyzers().SelectMany(static analyzer => analyzer.SupportedDiagnostics, static (analyzer, descriptor) => $"{descriptor.Id} | {descriptor.Category} | Warning | {analyzer.GetType().Name}");

        Assert.All(entries, entry => Assert.Contains(entry, releaseNotes, StringComparison.Ordinal));
    }

    [Fact]
    public void NoAnalyzerLooksAtGeneratedCode()
        => Assert.All(AnalyzerRunner.GetAnalyzers(), static analyzer => Assert.Equal(GeneratedCodeAnalysisFlags.None, GetGeneratedCodeAnalysis(analyzer)));

    private static GeneratedCodeAnalysisFlags? GetGeneratedCodeAnalysis(DiagnosticAnalyzer analyzer)
    {
        FakeAnalysisContext mockContext = new();

        analyzer.Initialize(mockContext);

        return mockContext.GeneratedCodeAnalysis;
    }

    private static HashSet<string> GetIdsOfDiagnosticIds()
        => typeof(DiagnosticIds)
            .GetFields(BindingFlags.Static | BindingFlags.NonPublic)
            .Where(static field => field.IsLiteral)
            .Select(static field => field.GetRawConstantValue())
            .OfType<string>()
            .Where(static value => value.StartsWith("RUL", StringComparison.Ordinal))
            .ToHashSet(StringComparer.Ordinal);

    private static string ReadReleaseNotes()
    {
        string folder = Path.Join(AppContext.BaseDirectory, "AnalyzerReleases");

        return string.Join('\n', Directory.GetFiles(folder, "AnalyzerReleases.*.md").Select(File.ReadAllText));
    }
}
