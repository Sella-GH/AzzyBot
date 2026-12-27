using System.Threading.Tasks;

using Microsoft.CodeAnalysis;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class AsyncArgumentCheckAnalyzerTests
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

        await AnalyzerRunner.VerifyAsync<AsyncArgumentCheckAnalyzer>(source);
    }

    [Theory]
    [InlineData("public async Task {|RUL0010:GetAsync|}(string name) { ArgumentNullException.ThrowIfNull(name); await SaveAsync(); }")]
    [InlineData("public async Task {|RUL0010:GetAsync|}(string name) { ArgumentException.ThrowIfNullOrWhiteSpace(name); await SaveAsync(); }")]
    [InlineData("public async Task {|RUL0010:GetAsync|}(int page) { ArgumentOutOfRangeException.ThrowIfNegativeOrZero(page); await SaveAsync(); }")]
    [InlineData("public async Task {|RUL0010:GetAsync|}(string name) { ArgumentOutOfRangeException.ThrowIfGreaterThan(name.Length, 5); await SaveAsync(); }")]
    [InlineData("""public async Task {|RUL0010:GetAsync|}(string name) { if (name.Length is 0) throw new ArgumentException("Empty", nameof(name)); await SaveAsync(); }""")]
    [InlineData("public async Task {|RUL0010:GetAsync|}(string? name) { string text = name ?? throw new ArgumentNullException(nameof(name)); await SaveAsync(text); }")]
    [InlineData("public async Task {|RUL0010:GetAsync|}(string name) { int length = name.Length; ArgumentOutOfRangeException.ThrowIfZero(name.Length); await SaveAsync(); }")]
    [InlineData("internal async Task<int> {|RUL0010:GetAsync|}(string name) { ArgumentNullException.ThrowIfNull(name); return await CountAsync(); }")]
    [InlineData("private async ValueTask {|RUL0010:GetAsync|}(string name) { ArgumentNullException.ThrowIfNull(name); await SaveAsync(); }")]
    [InlineData("public async Task<int> {|RUL0010:GetAsync|}(string name) { ArgumentNullException.ThrowIfNull(name); return 1; }")]
    [InlineData("public async IAsyncEnumerable<int> {|RUL0010:GetAsync|}(string name) { ArgumentNullException.ThrowIfNull(name); yield return await CountAsync(); }")]
    [InlineData("public async Task {|RUL0010:GetAsync|}(string name) { Validate(name, nameof(name)); await SaveAsync(); } private static void Validate(string value, string? paramName) { }")]
    [InlineData("public async Task {|RUL0010:GetAsync|}(string name) { try { ArgumentNullException.ThrowIfNull(name); await SaveAsync(); } finally { GC.KeepAlive(name); } }")]
    public async Task ReportsAnAsyncMethodThatChecksAnArgumentAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("public Task GetAsync(string name) { ArgumentNullException.ThrowIfNull(name); return SaveAsync(); }")]
    [InlineData("public async Task GetAsync(string name) => await SaveAsync(name);")]
    [InlineData("public async Task GetAsync(string name) { await SaveAsync(); ArgumentNullException.ThrowIfNull(name); }")]
    [InlineData("public async Task GetAsync(IAsyncEnumerable<string> names) { await foreach (string name in names) { ArgumentNullException.ThrowIfNull(name); } }")]
    [InlineData("public async Task GetAsync(object owner, bool closed) { ObjectDisposedException.ThrowIf(closed, owner); await SaveAsync(); }")]
    [InlineData("public async Task GetAsync(bool closed) { if (closed) throw new InvalidOperationException(); await SaveAsync(); }")]
    [InlineData("public async Task GetAsync(CancellationToken cancellationToken) { cancellationToken.ThrowIfCancellationRequested(); await SaveAsync(); }")]
    [InlineData("public async Task GetAsync(string name) { try { ArgumentNullException.ThrowIfNull(name); await SaveAsync(); } catch (ArgumentException) { } }")]
    [InlineData("public async Task GetAsync() { string? local = Environment.MachineName; ArgumentNullException.ThrowIfNull(local); await SaveAsync(); }")]
    [InlineData("public async void Load(string name) { ArgumentNullException.ThrowIfNull(name); await SaveAsync(); }")]
    [InlineData("""public async Task GetAsync() { Action<string> check = static name => ArgumentNullException.ThrowIfNull(name); check("a"); await SaveAsync(); }""")]
    [InlineData("""public async Task GetAsync() { await InnerAsync("a"); static async Task InnerAsync(string name) { ArgumentNullException.ThrowIfNull(name); await SaveAsync(); } }""")]
    [InlineData("""public async Task GetAsync() => await Task.Run(async () => { Func<string, Task> run = async name => { ArgumentNullException.ThrowIfNull(name); await SaveAsync(); }; await run("a"); });""")]
    public async Task DoesNotReportAMethodWithoutACheckOfTheCallAsync(string member)
        => await RunAsync(member);

    [Fact]
    public async Task ReportsAnImplementationAndAnOverrideBecauseTheySplitWithoutAChangeOfTheSignatureAsync()
        => await AnalyzerRunner.VerifyAsync<AsyncArgumentCheckAnalyzer>("""
            using System;
            using System.Threading.Tasks;

            public interface IStore
            {
                Task SaveAsync(string name);
            }

            public abstract class Base
            {
                public abstract Task LoadAsync(string name);
            }

            public class Store : Base, IStore
            {
                public async Task {|RUL0010:SaveAsync|}(string name)
                {
                    ArgumentNullException.ThrowIfNull(name);
                    await Task.Yield();
                }

                public override async Task {|RUL0010:LoadAsync|}(string name)
                {
                    ArgumentNullException.ThrowIfNull(name);
                    await Task.Yield();
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportInATestProjectAsync()
        => await AnalyzerRunner.VerifyAsync<AsyncArgumentCheckAnalyzer>
        (
            """
            using System;
            using System.Threading.Tasks;

            public static class Helper
            {
                public static async Task LoadAsync(string name)
                {
                    ArgumentNullException.ThrowIfNull(name);
                    await Task.Yield();
                }
            }
            """,
            isTestProject: true
        );

    [Fact]
    public async Task DoesNotReportTheEntryPointAsync()
        => await AnalyzerRunner.VerifyAsync<AsyncArgumentCheckAnalyzer>
        (
            """
            using System;
            using System.Threading.Tasks;

            internal static class Program
            {
                private static async Task Main(string[] args)
                {
                    ArgumentNullException.ThrowIfNull(args);
                    await Task.Yield();
                }
            }
            """,
            outputKind: OutputKind.ConsoleApplication
        );
}
