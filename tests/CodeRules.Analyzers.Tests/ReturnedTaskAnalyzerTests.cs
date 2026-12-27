using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ReturnedTaskAnalyzerTests
{
    private static async Task RunAsync(string members)
    {
        string source = $$"""
            using System;
            using System.Collections.Generic;
            using System.Linq.Expressions;
            using System.Runtime.CompilerServices;
            using System.Threading;
            using System.Threading.Tasks;

            public class Sample
            {
            {{members}}

                private static Task SaveAsync(string? name = null) => Task.CompletedTask;

                private static Task<int> CountAsync() => Task.FromResult(1);
            }
            """;

        await AnalyzerRunner.VerifyAsync<ReturnedTaskAnalyzer>(source);
    }

    [Theory]
    [InlineData("public Task GetAsync() => {|RUL0012:SaveAsync()|};")]
    [InlineData("public Task GetAsync() { return {|RUL0012:SaveAsync()|}; }")]
    [InlineData("public Task GetAsync() => {|RUL0012:CountAsync()|};")]
    [InlineData("public ValueTask<int> GetAsync() => {|RUL0012:new ValueTask<int>(CountAsync())|};")]
    [InlineData("public Task<int> GetAsync(bool isKnown) => {|RUL0012:isKnown ? CountAsync() : Task.FromResult(0)|};")]
    [InlineData("public Task GetAsync(bool isKnown) { if (isKnown) return {|RUL0012:Task.CompletedTask|}; return {|RUL0012:SaveAsync()|}; }")]
    [InlineData("public Task GetAsync(CancellationToken cancellationToken) { cancellationToken.ThrowIfCancellationRequested(); return {|RUL0012:SaveAsync()|}; }")]
    [InlineData("public async Task GetAsync() => await Task.Run(() => {|RUL0012:SaveAsync()|});")]
    [InlineData("public async Task GetAsync() { await InnerAsync(); static Task InnerAsync() => {|RUL0012:SaveAsync()|}; }")]
    [InlineData("public Task GetAsync(string name) { try { ArgumentNullException.ThrowIfNull(name); } catch (ArgumentException) { } return {|RUL0012:SaveAsync()|}; }")]
    public async Task ReportsAReturnedTaskAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("public Task GetAsync(string name) { ArgumentNullException.ThrowIfNull(name); return SaveAsync(name); }")]
    [InlineData("public Task GetAsync(string? name) => SaveAsync(name ?? throw new ArgumentNullException(nameof(name)));")]
    [InlineData("""public Task GetAsync(string name) { if (name.Length is 0) throw new ArgumentException("Empty", nameof(name)); return SaveAsync(name); }""")]
    public async Task DoesNotReportAMethodThatChecksAnArgumentAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("public async Task GetAsync() => await SaveAsync();")]
    [InlineData("public Task GetAsync() => Task.CompletedTask;")]
    [InlineData("public Task<int> GetAsync() => Task.FromResult(1);")]
    [InlineData("public ValueTask<int> GetAsync() => new(1);")]
    [InlineData("public ValueTask GetAsync() => ValueTask.CompletedTask;")]
    [InlineData("public Task GetAsync() => Task.FromException(new InvalidOperationException());")]
    [InlineData("public Task<int> GetAsync(int id) => id switch { 0 => Task.FromResult(1), _ => Task.FromResult(2) };")]
    [InlineData("public Task? GetAsync(bool isKnown) { if (isKnown) return null; return SaveAsync(); }")]
    [InlineData("public ValueTask GetAsync(bool isKnown) { if (isKnown) return default; return new ValueTask(SaveAsync()); }")]
    [InlineData("public Task GetAsync() => throw new NotSupportedException();")]
    [InlineData("public Task Running { get; } = SaveAsync();")]
    [InlineData("public Task Next => SaveAsync();")]
    [InlineData("public object Get() => SaveAsync();")]
    public async Task DoesNotReportAValueThatIsNoTaskOfACallAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("public Task GetAsync(ref int count) => SaveAsync();")]
    [InlineData("public Task GetAsync(ReadOnlySpan<char> name) => SaveAsync();")]
    [InlineData("public Task GetAsync(IDisposable owner) { using (owner) { return SaveAsync(); } }")]
    [InlineData("public Task GetAsync(IDisposable owner) { using IDisposable held = owner; return SaveAsync(); }")]
    [InlineData("public Task GetAsync() { try { return SaveAsync(); } catch (InvalidOperationException) { return Task.CompletedTask; } }")]
    [InlineData("public Task GetAsync(object gate) { lock (gate) { return SaveAsync(); } }")]
    [InlineData("[MethodImpl(MethodImplOptions.Synchronized)] public Task GetAsync() => SaveAsync();")]
    [InlineData("public Expression<Func<Task>> Get() => () => SaveAsync(null);")]
    public async Task DoesNotReportWhereAnAwaitIsImpossibleOrChangesABlockAsync(string member)
        => await RunAsync(member);

    [Fact]
    public async Task DoesNotReportUnsafeCodeAsync()
        => await AnalyzerRunner.VerifyUnsafeAsync<ReturnedTaskAnalyzer>
        (
            """
            using System.Threading.Tasks;

            public class Sample
            {
                public unsafe Task GetAsync() => Task.Delay(1);

                public Task GetOtherAsync()
                {
                    unsafe
                    {
                        return Task.Delay(1);
                    }
                }
            }
            """
        );
}
