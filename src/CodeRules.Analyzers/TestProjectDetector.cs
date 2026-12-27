using System;

using Microsoft.CodeAnalysis.Diagnostics;

namespace CodeRules.Analyzers;

/// <summary>
/// Tells whether the compilation belongs to a test project.
/// </summary>
internal static class TestProjectDetector
{
    private const string IsTestProjectKey = "build_property.IsTestProject";

    /// <summary>
    /// Gets whether the MSBuild property <c language="xml">IsTestProject</c> of the compilation is true.
    /// The build makes the property visible with a <c language="xml">CompilerVisibleProperty</c> item in Directory.Build.targets.
    /// </summary>
    /// <param name="options">The options of the analyser run.</param>
    /// <returns><see langword="true"/> for a test project.</returns>
    internal static bool IsTestProject(AnalyzerOptions options)
        => options.AnalyzerConfigOptionsProvider.GlobalOptions.TryGetValue(IsTestProjectKey, out string? value)
            && string.Equals(value, "true", StringComparison.OrdinalIgnoreCase);
}
