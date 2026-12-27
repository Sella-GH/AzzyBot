using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class CancellationCatchAnalyzerTests
{
    private static async Task RunAsync(string clause)
        => await AnalyzerRunner.VerifyAsync<CancellationCatchAnalyzer>($$"""
            using System;
            using System.IO;
            using System.Net.Http;
            using System.Threading;
            using System.Threading.Tasks;
            using Cancelled = System.Threading.Tasks.TaskCanceledException;

            public static class Sample
            {
                public static void Run(CancellationToken token)
                {
                    try
                    {
                        GC.Collect();
                    }
                    catch {{clause}}
                    {
                        Log(token);
                    }
                }

                private static bool IsExpected(Exception exception) => exception is IOException;

                private static void Log(object value) => GC.KeepAlive(value);
            }
            """);

    [Theory]
    [InlineData("({|RUL0014:TaskCanceledException|})")]
    [InlineData("({|RUL0014:TaskCanceledException|} exception) when (exception.InnerException is TimeoutException)")]
    [InlineData("(System.Threading.Tasks.{|RUL0014:TaskCanceledException|})")]
    [InlineData("({|RUL0014:Cancelled|})")]
    [InlineData("(Exception exception) when (exception is HttpRequestException or {|RUL0014:TaskCanceledException|})")]
    [InlineData("(Exception exception) when (exception is {|RUL0014:TaskCanceledException|} || exception is OperationCanceledException)")]
    [InlineData("(Exception exception) when (exception.GetType() == typeof({|RUL0014:TaskCanceledException|}))")]
    public async Task ReportsTheDerivedTypeInACatchAndItsFilterAsync(string clause)
        => await RunAsync(clause);

    [Theory]
    [InlineData("")]
    [InlineData("(OperationCanceledException)")]
    [InlineData("(OperationCanceledException exception) when (exception.InnerException is TimeoutException)")]
    [InlineData("(Exception exception) when (exception is HttpRequestException or OperationCanceledException)")]
    public async Task DoesNotReportTheBaseTypeAsync(string clause)
        => await RunAsync(clause);

    [Fact]
    public async Task DoesNotReportTheTypeOutsideACatchAsync()
        => await AnalyzerRunner.VerifyAsync<CancellationCatchAnalyzer>(AnalyzerRunner.InClass("""
                internal static Exception Create() => new System.Threading.Tasks.TaskCanceledException();
            """));
}
