using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class TrimSuppressionAnalyzerTests
{
    private static async Task RunAsync(string code)
        => await AnalyzerRunner.VerifyAsync<TrimSuppressionAnalyzer>($$"""
            using System;
            using System.Diagnostics.CodeAnalysis;

            public static class Sample
            {
                private const string Named = "IL3050";

            {{code}}
            }
            """);

    [Theory]
    [InlineData("#pragma warning disable {|RUL0021:IL2070|}\n")]
    [InlineData("#pragma warning disable CA1822, {|RUL0021:IL2026|}, {|RUL0021:IL3050|} // Kept by the context.\n")]
    [InlineData("""[{|RUL0021:SuppressMessage("Trimming", "IL2070:UnrecognizedReflectionPattern", Justification = "Kept.")|}] public static void Run() { }""")]
    [InlineData("""[{|RUL0021:SuppressMessage("AOT", "IL3050")|}] public static void Run() { }""")]
    [InlineData("""[{|RUL0021:SuppressMessage("AOT", Named)|}] public static void Run() { }""")]
    public async Task ReportsAFormThatThePublishDoesNotSeeAsync(string code)
        => await RunAsync(code);

    [Theory]
    [InlineData("#pragma warning disable CA1822 // IL2026 is not meant.\n")]
    [InlineData("#pragma warning disable\n")]
    [InlineData("#pragma warning restore IL2026\n")]
    [InlineData("""[UnconditionalSuppressMessage("Trimming", "IL2070:UnrecognizedReflectionPattern", Justification = "Kept.")] public static void Run() { }""")]
    [InlineData("""[SuppressMessage("Usage", "CA1801")] public static void Run() { }""")]
    [InlineData("""[SuppressMessage("Usage", "IL1000")] public static void Run() { }""")]
    [InlineData("""[SuppressMessage("Usage", "IL2")] public static void Run() { }""")]
    public async Task DoesNotReportAnotherFormOrAnotherWarningAsync(string code)
        => await RunAsync(code);
}
