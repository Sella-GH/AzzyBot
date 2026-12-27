using System;
using System.Collections.Generic;
using System.Collections.Immutable;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.Diagnostics;

using Xunit;

namespace CodeRules.Analyzers.Tests;

/// <summary>
/// Runs every rule over the sources of the analysers and of these tests, because no project can load the analysers that it builds.
/// </summary>
public sealed class SelfCheckTests
{
    private static readonly string[] SourceProjects = ["CodeRules.Analyzers", "CodeRules.Analyzers.Tests"];

    [Fact]
    public async Task TheSourcesOfTheAnalysersAndTheTestsHaveNoFindingAsync()
    {
        CancellationToken cancellationToken = TestContext.Current.CancellationToken;
        CSharpCompilationOptions options = new(OutputKind.DynamicallyLinkedLibrary, nullableContextOptions: NullableContextOptions.Enable);
        CSharpCompilation compilation = CSharpCompilation.Create("SelfCheck", await ReadSourcesAsync(cancellationToken), GetReferences(), options);

        // The rules that read types see nothing in a compilation with errors.
        Assert.DoesNotContain(compilation.GetDiagnostics(cancellationToken), static diagnostic => diagnostic.Severity is DiagnosticSeverity.Error);

        ImmutableArray<Diagnostic> found = await compilation
            .WithAnalyzers(AnalyzerRunner.GetAnalyzers())
            .GetAnalyzerDiagnosticsAsync(cancellationToken);

        Assert.Empty(found);
    }

    private static async Task<IReadOnlyList<SyntaxTree>> ReadSourcesAsync(CancellationToken cancellationToken)
    {
        List<SyntaxTree> trees = [];
        foreach (string project in SourceProjects)
        {
            // Each folder on its own, because a missing one would leave its files unchecked.
            string[] files = Directory.GetFiles(Path.Join(AppContext.BaseDirectory, "Source", project), "*.cs");
            Assert.NotEmpty(files);

            foreach (string file in files)
            {
                string text = await File.ReadAllTextAsync(file, cancellationToken);
                trees.Add(CSharpSyntaxTree.ParseText(text, path: file, cancellationToken: cancellationToken));
            }
        }

        return trees;
    }

    private static IEnumerable<MetadataReference> GetReferences()
    {
        string platform = AppContext.GetData("TRUSTED_PLATFORM_ASSEMBLIES") as string ?? string.Empty;

        // The sources themselves stand for the two assemblies of this project.
        return platform
            .Split(Path.PathSeparator)
            .Where(static file => !Path.GetFileName(file).StartsWith("CodeRules.", StringComparison.Ordinal))
            .Select(static file => MetadataReference.CreateFromFile(file));
    }
}
