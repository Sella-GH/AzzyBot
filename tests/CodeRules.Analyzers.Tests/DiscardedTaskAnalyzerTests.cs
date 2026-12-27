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

                private static int Count(out int rest) => rest = 1;

                {{code}}
            }
            """);

    [Theory]
    [InlineData("public static void Run() { {|RUL0018:_ = SaveAsync()|}; }")]
    [InlineData("public static async Task RunAsync() { {|RUL0018:_ = SaveAsync()|}; await SaveAsync(); }")]
    [InlineData("public static void Run() { {|RUL0018:_ = CountAsync()|}; }")]
    [InlineData("public static void Run() { {|RUL0018:_ = WriteAsync()|}; }")]
    [InlineData("public static void Run() => {|RUL0018:_ = Task.Run(SaveAsync)|};")]
    [InlineData("public static Action Run() => () => {|RUL0018:_ = SaveAsync()|};")]
    public async Task ReportsADiscardedTaskAsync(string code)
        => await RunAsync(code);

    [Theory]
    [InlineData("public static async Task RunAsync() { _ = await CountAsync(); }")]
    [InlineData("public static void Run() { _ = Count(out _); }")]
    [InlineData("public static void Run(List<Task> tasks) { tasks.Add(SaveAsync()); }")]
    [InlineData("public static Task Run() { Task saved = SaveAsync(); return saved; }")]
    [InlineData("public static void Run() { object _; _ = SaveAsync(); }")]
    public async Task DoesNotReportAnythingElseAsync(string code)
        => await RunAsync(code);
}
