using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class BracesRequiredStatementTests
{
    private static async Task RunAsync(string body)
    {
        string source = $$"""
            using System;
            using System.Threading.Tasks;

            internal class Sample
            {
                private readonly object _gate = new();

                private async Task RunAsync(int[] numbers, IAsyncDisposable disposable, IDisposable first, bool flag)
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
    [InlineData("foreach ((int a, int b) in new[] { (1, 2) }) {|RUL0001:Console.WriteLine(a + b);|}")]
    [InlineData("while (flag) {|RUL0001:flag = false;|}")]
    [InlineData("do {|RUL0001:flag = false;|} while (flag);")]
    [InlineData("using (first) {|RUL0001:Console.WriteLine();|}")]
    [InlineData("lock (_gate) {|RUL0001:Console.WriteLine();|}")]
    public async Task ReportsAStatementWithoutBracesAsync(string body)
        => await RunAsync(body);

    [Fact]
    public async Task ReportsAFixedStatementWithoutBracesAsync()
        => await RunUnsafeAsync("fixed (int* pointer = numbers) {|RUL0001:_ = *pointer;|}");

    [Fact]
    public async Task AcceptsAStackOfAwaitUsingAndUsingAsync()
        => await RunAsync("await using (disposable) using (first) { Console.WriteLine(); }");

    [Fact]
    public async Task AcceptsStackedFixedStatementsAsync()
        => await RunUnsafeAsync("fixed (int* a = numbers) fixed (int* b = numbers) { _ = *a + *b; }");
}
