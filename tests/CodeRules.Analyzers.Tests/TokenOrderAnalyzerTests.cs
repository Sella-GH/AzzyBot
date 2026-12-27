using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class TokenOrderAnalyzerTests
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

        await AnalyzerRunner.VerifyAsync<TokenOrderAnalyzer>(source);
    }

    [Theory]
    [InlineData("public Task GetAsync(CancellationToken {|RUL0011:cancellationToken|}, string name) => SaveAsync(name);")]
    [InlineData("""public Task GetAsync(CancellationToken {|RUL0011:cancellationToken|}, string name = "a") => SaveAsync(name);""")]
    [InlineData("""public Task GetAsync(CancellationToken {|RUL0011:cancellationToken|} = default, string name = "a") => SaveAsync(name);""")]
    [InlineData("public Task GetAsync(string name, IProgress<double> {|RUL0011:progress|}, CancellationToken cancellationToken) => SaveAsync(name);")]
    [InlineData("public Task GetAsync(string name, IProgress<double>? {|RUL0011:progress|} = null, CancellationToken cancellationToken = default) => SaveAsync(name);")]
    [InlineData("public Task GetAsync(string name, Progress<double> {|RUL0011:progress|}, CancellationToken cancellationToken) => SaveAsync(name);")]
    [InlineData("public Task GetAsync(CancellationToken {|RUL0011:cancellationToken|}, IProgress<double> progress, string name) => SaveAsync(name);")]
    [InlineData("private static void Get(CancellationToken {|RUL0011:cancellationToken|}, int count) { }")]
    [InlineData("public Sample(CancellationToken {|RUL0011:cancellationToken|}, string name) { }")]
    [InlineData("public Task GetAsync(CancellationToken {|RUL0011:first|}, string name, CancellationToken second) => SaveAsync(name);")]
    public async Task ReportsAParameterInTheWrongPlaceAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("public Task GetAsync(string name, CancellationToken cancellationToken) => SaveAsync(name);")]
    [InlineData("public Task GetAsync(string name, CancellationToken cancellationToken, IProgress<double>? progress = null) => SaveAsync(name);")]
    [InlineData("public Task GetAsync(string name, CancellationToken cancellationToken = default, IProgress<double>? progress = null) => SaveAsync(name);")]
    [InlineData("public Task GetAsync(string name, CancellationToken first, CancellationToken second) => SaveAsync(name);")]
    [InlineData("public Task GetAsync(IProgress<double> progress, string name) => SaveAsync(name);")]
    [InlineData("public Task GetAsync(CancellationToken cancellationToken, params string[] names) => SaveAsync();")]
    [InlineData("""public Task GetAsync(CancellationToken cancellationToken = default, [CallerMemberName] string name = "") => SaveAsync(name);""")]
    [InlineData("public bool TryGet(CancellationToken cancellationToken, out int count) { count = 0; return false; }")]
    [InlineData("""public Task GetAsync() { return InnerAsync(default, "a"); static Task InnerAsync(CancellationToken cancellationToken, string name) => SaveAsync(name); }""")]
    public async Task DoesNotReportTheOrderAsync(string member)
        => await RunAsync(member);

    [Fact]
    public async Task ReportsTheDeclarationAndNotWhatItDictatesAsync()
        => await AnalyzerRunner.VerifyAsync<TokenOrderAnalyzer>("""
            using System;
            using System.Threading;

            public interface IStore
            {
                void Save(IProgress<double> {|RUL0011:progress|}, CancellationToken cancellationToken);
            }

            public abstract class Base
            {
                protected abstract void Load(CancellationToken {|RUL0011:cancellationToken|}, string name);
            }

            public class Store : Base, IStore
            {
                public void Save(IProgress<double> progress, CancellationToken cancellationToken) { }

                protected override void Load(CancellationToken cancellationToken, string name) { }
            }
            """);

    [Fact]
    public async Task DoesNotReportATokenThatAMethodExtendsAsync()
        => await AnalyzerRunner.VerifyAsync<TokenOrderAnalyzer>("""
            using System.Threading;

            public static class Extensions
            {
                public static void Register(this CancellationToken cancellationToken, string name) { }

                public static void Register(this string name, CancellationToken {|RUL0011:cancellationToken|}, int count) { }
            }
            """);

    [Fact]
    public async Task ReportsAPartialMethodOnceAsync()
        => await AnalyzerRunner.VerifyAsync<TokenOrderAnalyzer>("""
            using System.Threading;

            public partial class Sample
            {
                public partial void Save(CancellationToken {|RUL0011:cancellationToken|}, string name);
            }

            public partial class Sample
            {
                public partial void Save(CancellationToken cancellationToken, string name) { }
            }
            """);
}
