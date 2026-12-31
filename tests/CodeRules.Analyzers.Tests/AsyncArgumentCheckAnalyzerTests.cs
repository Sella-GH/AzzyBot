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
    [InlineData("public async Task {|RUL0010:GetAsync|}(string name) { ArgumentException.ThrowIfNullOrWhiteSpace(name); await SaveAsync(); }")]
    [InlineData("public async Task<int> {|RUL0010:GetAsync|}(string name) { ArgumentNullException.ThrowIfNull(name); return 1; }")]
    [InlineData("public async Task {|RUL0010:GetAsync|}(string name) { Validate(name, nameof(name)); await SaveAsync(); } private static void Validate(string value, string? paramName) { }")]
    [InlineData("public async Task {|RUL0010:GetAsync|}(string name) { try { ArgumentNullException.ThrowIfNull(name); await SaveAsync(); } finally { GC.KeepAlive(name); } }")]
    [InlineData("""public async Task {|RUL0010:GetAsync|}(string name) { foreach (char letter in name) { } if (name is "skip") return; ArgumentNullException.ThrowIfNull(name); await SaveAsync(); }""")]
    [InlineData("""public async Task {|RUL0010:GetAsync|}(string name) { try { GC.KeepAlive(int.Parse(name)); } catch (FormatException exception) { throw new ArgumentException("No number.", nameof(name), exception); } await SaveAsync(); }""")]
    public async Task ReportsAnAsyncMethodThatChecksAnArgumentAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("public Task GetAsync(string name) { ArgumentNullException.ThrowIfNull(name); return SaveAsync(); }")]
    [InlineData("public async Task GetAsync(string name) { await SaveAsync(); ArgumentNullException.ThrowIfNull(name); await SaveAsync(); }")]
    [InlineData("public async Task GetAsync(IAsyncEnumerable<int> items) { await foreach (int item in items) { } ArgumentNullException.ThrowIfNull(items); } public async IAsyncEnumerable<int> ListAsync(string name) { yield return 1; ArgumentNullException.ThrowIfNull(name); await SaveAsync(); }")]
    [InlineData("public async Task GetAsync(string name) { Console.WriteLine(name); Keep(name, nameof(name)); Trim(name, nameof(name)); await SaveAsync(); } private void Keep(string value, string paramName) { } private static string Trim(string value, string paramName) => value;")]
    [InlineData("public async Task GetAsync(ArgumentException? failure) { try { GC.Collect(); } catch (InvalidOperationException) { throw; } if (failure is not null) throw failure; await SaveAsync(); }")]
    [InlineData("public async Task GetAsync(string name) { try { ArgumentNullException.ThrowIfNull(name); await SaveAsync(); } catch (ArgumentException) { } }")]
    [InlineData("public async Task GetAsync() { string? local = Environment.MachineName; ArgumentNullException.ThrowIfNull(local); await SaveAsync(); }")]
    [InlineData("public async void Load(string name) { ArgumentNullException.ThrowIfNull(name); await SaveAsync(); }")]
    [InlineData("""public async Task GetAsync() { Action<string> check = static name => ArgumentNullException.ThrowIfNull(name); check("a"); await SaveAsync(); }""")]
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
