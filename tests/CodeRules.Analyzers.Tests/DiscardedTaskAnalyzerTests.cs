using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class DiscardedTaskAnalyzerTests
{
    private static async Task RunAsync(string code)
        => await AnalyzerRunner.VerifyAsync<DiscardedTaskAnalyzer>($$"""
            using System;
            using System.Collections.Generic;
            using System.Threading.Tasks;

            public static class Sample
            {
                private static async Task SaveAsync() => await Task.Delay(1);

                private static async Task<int> CountAsync() => await Task.FromResult(1);

                private static async ValueTask WriteAsync() => await Task.Delay(1);

                {{code}}
            }
            """);

    [Fact]
    public async Task ReportsADiscardedTaskAsync()
        => await RunAsync("public static void Run() { {|RUL0018:_ = WriteAsync()|}; }");

    [Theory]
    [InlineData("public static async Task RunAsync() { _ = await CountAsync(); }")]
    [InlineData("public static void Run() { object _; _ = SaveAsync(); }")]
    public async Task DoesNotReportAnythingElseAsync(string code)
        => await RunAsync(code);
}
