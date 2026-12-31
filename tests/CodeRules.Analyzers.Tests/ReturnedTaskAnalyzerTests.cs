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
    [InlineData("public ValueTask<int> GetAsync() => {|RUL0012:new ValueTask<int>(CountAsync())|};")]
    [InlineData("public Task<int> GetAsync(bool isKnown) => {|RUL0012:isKnown ? CountAsync() : Task.FromResult(0)|};")]
    [InlineData("public Task GetAsync(bool isKnown) { if (isKnown) return {|RUL0012:Task.CompletedTask|}; return {|RUL0012:SaveAsync()|}; }")]
    [InlineData("public async Task GetAsync() { await InnerAsync(); static Task InnerAsync() => {|RUL0012:SaveAsync()|}; }")]
    [InlineData("public Task GetAsync() => {|RUL0012:Task.Delay(1)|};")]
    [InlineData("public Task GetAsync() => {|RUL0012:CompletedTask|}; public Task LoadAsync() => {|RUL0012:FromResult()|}; private static Task CompletedTask => SaveAsync(); private static async Task FromResult() => await SaveAsync();")]
    [InlineData("public Task GetAsync(Task pending) => {|RUL0012:pending|};")]
    [InlineData("public Task<int> GetAsync(bool isKnown) => {|RUL0012:isKnown ? Task.FromResult(0) : CountAsync()|};")]
    [InlineData("public Task<int> GetAsync(int id) => {|RUL0012:id switch { 0 => Task.FromResult(1), _ => CountAsync() }|};")]
    [InlineData("public sealed class Store : IAsyncDisposable { ValueTask IAsyncDisposable.DisposeAsync() => {|RUL0012:new ValueTask(Task.Delay(1))|}; }")]
    [InlineData("public ref struct Reader { public Task ReadAsync() => SaveAsync(); public static Task CloseAsync() => {|RUL0012:SaveAsync()|}; }")]
    [InlineData("public async Task GetAsync() { try { await Task.Run(() => {|RUL0012:SaveAsync()|}); } finally { GC.Collect(); } }")]
    [InlineData("""public Task GetAsync() { static string Name() { return "a"; } return {|RUL0012:SaveAsync(Name())|}; }""")]
    [InlineData("public Task GetAsync(bool isReady) { if (isReady) return {|RUL0012:SaveAsync()|}; using CancellationTokenSource source = new(); throw new OperationCanceledException(source.Token); }")]
    public async Task ReportsAReturnedTaskAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("public Task GetAsync(string? name) => SaveAsync(name ?? throw new ArgumentNullException(nameof(name)));")]
    [InlineData("""public async Task GetAsync() { try { await StoreAsync("a"); static Task StoreAsync(string name) { ArgumentNullException.ThrowIfNull(name); return SaveAsync(name); } } catch (InvalidOperationException) { } }""")]
    public async Task DoesNotReportAMethodThatChecksAnArgumentAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("public ValueTask<int> GetAsync() => new(1);")]
    [InlineData("public ValueTask GetAsync() => new ValueTask();")]
    [InlineData("public Task GetAsync(bool isFailed, CancellationToken token) => isFailed ? Task.FromException(new InvalidOperationException()) : Task.FromCanceled(token);")]
    [InlineData("public Task<int> GetAsync(int id) => id switch { 0 => Task.FromResult(1), _ => Task.FromResult(2) };")]
    [InlineData("public ValueTask GetAsync(bool isKnown) { if (isKnown) return default; return new ValueTask(SaveAsync()); }")]
    [InlineData("public object Get() => SaveAsync();")]
    public async Task DoesNotReportAValueThatIsNoTaskOfACallAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("public Task GetAsync(ref int count) => SaveAsync();")]
    [InlineData("public Task GetAsync(ReadOnlySpan<char> name) => SaveAsync();")]
    [InlineData("public Task GetAsync(IDisposable owner) { using (owner) { return SaveAsync(); } }")]
    [InlineData("public Task GetAsync(IDisposable owner) { using IDisposable held = owner; return SaveAsync(); }")]
    [InlineData("public Task GetAsync() { try { return SaveAsync(); } catch (InvalidOperationException) { return Task.CompletedTask; } }")]
    [InlineData("public Task GetAsync(object? gate) { if (gate is null) return SaveAsync(); lock (gate) { return SaveAsync(); } }")]
    [InlineData("public Task Pending { get { return SaveAsync(); } }")]
    [InlineData("[MethodImpl(MethodImplOptions.Synchronized)] public Task GetAsync() => SaveAsync();")]
    [InlineData("public Expression<Func<Task>> Get() => () => SaveAsync(null);")]
    public async Task DoesNotReportWhereAnAwaitIsImpossibleOrChangesABlockAsync(string member)
        => await RunAsync(member);

    [Fact]
    public async Task DoesNotReportAnAsyncMethodWhoseResultIsATaskAsync()
        => await RunAsync("public async Task<Task> GetAsync(Task first, Task second) => await Task.WhenAny(first, second);");

    [Fact]
    public async Task DoesNotReportUnsafeCodeAsync()
        => await AnalyzerRunner.VerifyUnsafeAsync<ReturnedTaskAnalyzer>
        (
            """
            using System;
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

                public async Task GetThirdAsync()
                {
                    unsafe
                    {
                        Func<Task> save = () => Task.Delay(1);
                    }

                    await InnerAsync();

                    static unsafe Task InnerAsync() => Task.Delay(1);
                }
            }
            """
        );
}
