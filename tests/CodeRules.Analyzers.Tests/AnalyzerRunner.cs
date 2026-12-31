using System;
using System.Collections.Immutable;
using System.Linq;
using System.Threading.Tasks;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Testing;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Testing;

using Xunit;

namespace CodeRules.Analyzers.Tests;

/// <summary>
/// Runs one analyser over a source text.
/// </summary>
/// <remarks>
/// The expected diagnostics are marked in the source as <c language="csharp">{|RUL0001:code|}</c>.
/// </remarks>
internal static class AnalyzerRunner
{
    private const string TestProjectConfig = "is_global = true\nbuild_property.IsTestProject = true\n";

    /// <summary>
    /// Verifies that the analyser reports exactly the marked spans and nothing else.
    /// </summary>
    /// <typeparam name="TAnalyzer">The analyser.</typeparam>
    /// <param name="source">The source text with its markup.</param>
    /// <param name="isTestProject">Whether the compilation is a test project, as the build property <c language="xml">IsTestProject</c> says.</param>
    /// <param name="outputKind">The kind of the compilation, which has to be a program for a source with top-level statements.</param>
    /// <returns>The task of the verification.</returns>
    internal static async Task VerifyAsync<TAnalyzer>(string source, bool isTestProject = false, OutputKind outputKind = OutputKind.DynamicallyLinkedLibrary)
        where TAnalyzer : DiagnosticAnalyzer, new()
    {
        CSharpAnalyzerTest<TAnalyzer, DefaultVerifier> test = CreateTest<TAnalyzer>(source);

        test.TestState.OutputKind = outputKind;
        if (isTestProject)
            test.TestState.AnalyzerConfigFiles.Add(("/.globalconfig", TestProjectConfig));

        await test.RunAsync(TestContext.Current.CancellationToken);
    }

    /// <summary>
    /// Verifies that the analyser reports one diagnostic with the message, at the place that is marked as <c language="csharp">{|#0:code|}</c>.
    /// </summary>
    /// <typeparam name="TAnalyzer">The analyser.</typeparam>
    /// <param name="source">The source text with its markup.</param>
    /// <param name="id">The identifier of the rule.</param>
    /// <param name="message">The whole message.</param>
    /// <returns>The task of the verification.</returns>
    internal static async Task VerifyMessageAsync<TAnalyzer>(string source, string id, string message)
        where TAnalyzer : DiagnosticAnalyzer, new()
    {
        CSharpAnalyzerTest<TAnalyzer, DefaultVerifier> test = CreateTest<TAnalyzer>(source);
        test.ExpectedDiagnostics.Add(DiagnosticResult.CompilerWarning(id).WithLocation(0).WithMessage(message));

        await test.RunAsync(TestContext.Current.CancellationToken);
    }

    /// <summary>
    /// Verifies a source of a compilation whose build property <c language="xml">IsTestProject</c> has the value, in the same way as <see cref="VerifyAsync{TAnalyzer}"/>.
    /// </summary>
    /// <typeparam name="TAnalyzer">The analyser.</typeparam>
    /// <param name="source">The source text with its markup.</param>
    /// <param name="value">The value of the build property.</param>
    /// <returns>The task of the verification.</returns>
    internal static async Task VerifyTestPropertyAsync<TAnalyzer>(string source, string value)
        where TAnalyzer : DiagnosticAnalyzer, new()
    {
        CSharpAnalyzerTest<TAnalyzer, DefaultVerifier> test = CreateTest<TAnalyzer>(source);
        test.TestState.AnalyzerConfigFiles.Add(("/.globalconfig", $"is_global = true\nbuild_property.IsTestProject = {value}\n"));

        await test.RunAsync(TestContext.Current.CancellationToken);
    }

    /// <summary>
    /// Verifies a source with unsafe code, in the same way as <see cref="VerifyAsync{TAnalyzer}"/>.
    /// </summary>
    /// <typeparam name="TAnalyzer">The analyser.</typeparam>
    /// <param name="source">The source text with its markup.</param>
    /// <returns>The task of the verification.</returns>
    internal static async Task VerifyUnsafeAsync<TAnalyzer>(string source)
        where TAnalyzer : DiagnosticAnalyzer, new()
    {
        CSharpAnalyzerTest<TAnalyzer, DefaultVerifier> test = CreateTest<TAnalyzer>(source);
        test.SolutionTransforms.Add(AllowUnsafe);

        await test.RunAsync(TestContext.Current.CancellationToken);
    }

    /// <summary>
    /// Verifies a source that is parsed with other options, such as an older language version, in the same way as <see cref="VerifyAsync{TAnalyzer}"/>.
    /// </summary>
    /// <typeparam name="TAnalyzer">The analyser.</typeparam>
    /// <param name="source">The source text with its markup.</param>
    /// <param name="change">Gives the options of the parser from the default ones.</param>
    /// <returns>The task of the verification.</returns>
    internal static async Task VerifyParsedAsync<TAnalyzer>(string source, Func<CSharpParseOptions, CSharpParseOptions> change)
        where TAnalyzer : DiagnosticAnalyzer, new()
    {
        CSharpAnalyzerTest<TAnalyzer, DefaultVerifier> test = CreateTest<TAnalyzer>(source);
        test.SolutionTransforms.Add((solution, projectId) => ChangeParseOptions(solution, projectId, change));

        await test.RunAsync(TestContext.Current.CancellationToken);
    }

    /// <summary>
    /// Gives the source of a class with the members, after a <c language="csharp">using System;</c> directive.
    /// </summary>
    /// <param name="members">The members of the class with their markup.</param>
    /// <returns>The source text.</returns>
    internal static string InClass(string members)
        => $$"""
            using System;

            internal sealed class Sample
            {
            {{members}}
            }
            """;

    /// <summary>
    /// Creates every analyser of the project.
    /// </summary>
    /// <returns>The analysers.</returns>
    internal static ImmutableArray<DiagnosticAnalyzer> GetAnalyzers()
        => [.. typeof(DiagnosticIds).Assembly
            .GetTypes()
            .Where(static type => !type.IsAbstract && type.IsSubclassOf(typeof(DiagnosticAnalyzer)))
            .Select(Create)
            .OfType<DiagnosticAnalyzer>()];

    private static CSharpAnalyzerTest<TAnalyzer, DefaultVerifier> CreateTest<TAnalyzer>(string source)
        where TAnalyzer : DiagnosticAnalyzer, new()
        => new()
        {
            TestCode = source,
            ReferenceAssemblies = ReferenceAssemblies.Net.Net100
        };

    private static object? Create(Type type)
        => Activator.CreateInstance(type);

    private static Solution ChangeParseOptions(Solution solution, ProjectId projectId, Func<CSharpParseOptions, CSharpParseOptions> change)
        => (solution.GetProject(projectId)?.ParseOptions is CSharpParseOptions options)
            ? solution.WithProjectParseOptions(projectId, change(options))
            : solution;

    private static Solution AllowUnsafe(Solution solution, ProjectId projectId)
        => (solution.GetProject(projectId)?.CompilationOptions is CSharpCompilationOptions options)
            ? solution.WithProjectCompilationOptions(projectId, options.WithAllowUnsafe(true))
            : solution;
}
