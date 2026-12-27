using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class BracesRequiredStatementTests
{
    private static async Task RunAsync(string body)
    {
        string source = $$"""
            using System;
            using System.Collections.Generic;
            using System.IO;
            using System.Threading.Tasks;

            internal class Sample
            {
                private readonly object _gate = new();

                private async Task RunAsync(int[] numbers, IAsyncEnumerable<int> stream, IAsyncDisposable disposable, IDisposable first, IDisposable second, bool flag)
                {
            {{body}}
                    await Task.CompletedTask;
                }
            }
            """;

        await AnalyzerRunner.VerifyAsync<BracesRequiredAnalyzer>(source);
    }

    private static async Task RunUnsafeAsync(string body)
    {
        string source = $$"""
            internal unsafe class Sample
            {
                private static void Run(int[] numbers)
                {
            {{body}}
                }
            }
            """;

        await AnalyzerRunner.VerifyUnsafeAsync<BracesRequiredAnalyzer>(source);
    }

    [Theory]
    [InlineData("for (int i = 0; i < 3; i++) {|RUL0001:Console.WriteLine(i);|}")]
    [InlineData("foreach (int number in numbers) {|RUL0001:Console.WriteLine(number);|}")]
    [InlineData("await foreach (int number in stream) {|RUL0001:Console.WriteLine(number);|}")]
    [InlineData("foreach ((int a, int b) in new[] { (1, 2) }) {|RUL0001:Console.WriteLine(a + b);|}")]
    [InlineData("while (flag) {|RUL0001:flag = false;|}")]
    [InlineData("do {|RUL0001:flag = false;|} while (flag);")]
    [InlineData("using (first) {|RUL0001:Console.WriteLine();|}")]
    [InlineData("await using (disposable) {|RUL0001:Console.WriteLine();|}")]
    [InlineData("lock (_gate) {|RUL0001:Console.WriteLine();|}")]
    [InlineData("while (flag){|RUL0001:;|}")]
    public async Task ReportsAStatementWithoutBracesAsync(string body)
        => await RunAsync(body);

    [Theory]
    [InlineData("for (int i = 0; i < 3; i++) { Console.WriteLine(i); }")]
    [InlineData("foreach (int number in numbers) { Console.WriteLine(number); }")]
    [InlineData("await foreach (int number in stream) { Console.WriteLine(number); }")]
    [InlineData("while (flag) { flag = false; }")]
    [InlineData("do { flag = false; } while (flag);")]
    [InlineData("using (first) { Console.WriteLine(); }")]
    [InlineData("await using (disposable) { Console.WriteLine(); }")]
    [InlineData("lock (_gate) { Console.WriteLine(); }")]
    [InlineData("using IDisposable declared = first; Console.WriteLine();")]
    public async Task AcceptsAStatementWithBracesAsync(string body)
        => await RunAsync(body);

    [Fact]
    public async Task AcceptsAFixedStatementWithBracesAsync()
        => await RunUnsafeAsync("fixed (int* pointer = numbers) { _ = *pointer; }");

    [Fact]
    public async Task ReportsAFixedStatementWithoutBracesAsync()
        => await RunUnsafeAsync("fixed (int* pointer = numbers) {|RUL0001:_ = *pointer;|}");

    [Fact]
    public async Task AcceptsStackedUsingStatementsAsync()
        => await RunAsync("using (first) using (second) { Console.WriteLine(); }");

    [Fact]
    public async Task AcceptsAStackOfAwaitUsingAndUsingAsync()
        => await RunAsync("await using (disposable) using (first) { Console.WriteLine(); }");

    [Fact]
    public async Task ReportsTheLastUsingOfAStackWithoutBracesAsync()
        => await RunAsync("using (first) using (second) {|RUL0001:Console.WriteLine();|}");

    [Fact]
    public async Task AcceptsStackedFixedStatementsAsync()
        => await RunUnsafeAsync("fixed (int* a = numbers) fixed (int* b = numbers) { _ = *a + *b; }");

    [Fact]
    public async Task ReportsTheLastFixedOfAStackWithoutBracesAsync()
        => await RunUnsafeAsync("fixed (int* a = numbers) fixed (int* b = numbers) {|RUL0001:_ = *a + *b;|}");

    [Fact]
    public async Task ReportsAUsingAroundAnotherStatementKindAsync()
        => await RunAsync("using (first) {|RUL0001:lock (_gate) { Console.WriteLine(); }|}");

    [Fact]
    public async Task DoesNotReportAnIfAsync()
        => await RunAsync("if (flag) Console.WriteLine();");

    [Fact]
    public async Task ReportsBothBranchesOfAnIfWithElseAsync()
        => await RunAsync("if (flag) {|RUL0001:Console.WriteLine();|} else {|RUL0001:Console.WriteLine(0);|}");

    [Fact]
    public async Task ReportsALoopInsideAnIfWithoutBracesAsync()
        => await RunAsync("if (flag) while (flag) {|RUL0001:flag = false;|}");
}
