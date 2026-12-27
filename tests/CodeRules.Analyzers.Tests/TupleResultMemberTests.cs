using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class TupleResultMemberTests
{
    private static async Task RunAsync(string members, bool isTestProject = false)
    {
        string source = $$"""
            using System;
            using System.Collections.Generic;
            using System.Threading.Tasks;

            internal class Sample
            {
            {{members}}
            }
            """;

        await AnalyzerRunner.VerifyAsync<TupleResultAnalyzer>(source, isTestProject: isTestProject);
    }

    [Theory]
    [InlineData("""public (int, string) {|RUL0005:Get|}() => (1, "a");""")]
    [InlineData("""public (int Id, string Name) {|RUL0005:Get|}() => (1, "a");""")]
    [InlineData("protected (int, int) {|RUL0005:Get|}() => (1, 2);")]
    [InlineData("protected internal (int, int) {|RUL0005:Get|}() => (1, 2);")]
    [InlineData("public static (int, int) {|RUL0005:Get|}() => (1, 2);")]
    [InlineData("public ValueTuple<int, int> {|RUL0005:Get|}() => (1, 2);")]
    [InlineData("public (int, int)? {|RUL0005:Get|}() => null;")]
    [InlineData("public Task<(int, int)> {|RUL0005:GetAsync|}() => Task.FromResult((1, 2));")]
    [InlineData("public ValueTask<(int, int)> {|RUL0005:GetAsync|}() => new((1, 2));")]
    [InlineData("public IAsyncEnumerable<(int, int)> {|RUL0005:Stream|}() => throw new NotSupportedException();")]
    [InlineData("""public async Task<(int Id, string Name)> {|RUL0005:GetAsync|}() => await Task.FromResult((1, "a"));""")]
    public async Task ReportsATupleReturnedByAPublicOrProtectedMethodAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("private (int, int) Get() => (1, 2);")]
    [InlineData("(int, int) Get() => (1, 2);")]
    [InlineData("private static (int, int) Get() => (1, 2);")]
    [InlineData("private Task<(int, int)> GetAsync() => Task.FromResult((1, 2));")]
    [InlineData("private protected (int, int) Get() => (1, 2);")]
    [InlineData("internal (int, int) Get() => (1, 2);")]
    [InlineData("internal static (int, int) Get() => (1, 2);")]
    [InlineData("internal Task<(int, int)> GetAsync() => Task.FromResult((1, 2));")]
    public async Task DoesNotReportAPrivateOrInternalMethodAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("public Money Get() => new(1);")]
    [InlineData("public int Get() => 1;")]
    [InlineData("public Task<Money> GetAsync() => Task.FromResult(new Money(1));")]
    [InlineData("public ValueTask<int> GetAsync() => new(1);")]
    [InlineData("public IAsyncEnumerable<Money> Stream() => throw new NotSupportedException();")]
    [InlineData("public List<(int, int)> Get() => [];")]
    [InlineData("public Tuple<int, int> Get() => Tuple.Create(1, 2);")]
    [InlineData("public void Set((int, int) pair) { }")]
    [InlineData("public (int, int) Property { get; } = (1, 2);")]
    [InlineData("public Task GetAsync() => Task.CompletedTask;")]
    [InlineData("public Sample((int, int) pair) { }")]
    [InlineData("public (int, int) Field = (1, 2);")]
    public async Task DoesNotReportOtherShapesAsync(string member)
        => await RunAsync($"{member}\ninternal readonly struct Money {{ public Money(int amount) {{ }} }}");

    [Fact]
    public async Task DoesNotReportALocalFunctionOrALambdaAsync()
    {
        const string Source = """
            public int Run()
            {
                (int, int) Local() => (1, 2);
                Func<(int, int)> lambda = () => (1, 2);
                return Local().Item1 + lambda().Item2;
            }
        """;

        await RunAsync(Source);
    }

    [Fact]
    public async Task DoesNotReportAnOverrideAsync()
    {
        const string Source = """
        public abstract class Base
        {
            public abstract (int, int) {|RUL0005:Get|}();

            public virtual (int, int) {|RUL0005:Other|}() => (1, 2);
        }

        public class Derived : Base
        {
            public override (int, int) Get() => (1, 2);

            public override (int, int) Other() => (3, 4);
        }
        """;

        await AnalyzerRunner.VerifyAsync<TupleResultAnalyzer>(Source);
    }

    [Fact]
    public async Task DoesNotReportAnInterfaceImplementationAsync()
    {
        const string Source = """
        public interface ISample
        {
            (int, int) {|RUL0005:Get|}();
        }

        public class Implicit : ISample
        {
            public (int, int) Get() => (1, 2);
        }

        public class Explicit : ISample
        {
            (int, int) ISample.Get() => (1, 2);
        }
        """;

        await AnalyzerRunner.VerifyAsync<TupleResultAnalyzer>(Source);
    }

    [Theory]
    [InlineData("public (int, int) Get() => (1, 2);")]
    [InlineData("protected Task<(int, int)> GetAsync() => Task.FromResult((1, 2));")]
    public async Task DoesNotReportInATestProjectAsync(string member)
        => await RunAsync(member, isTestProject: true);

    [Fact]
    public async Task ReportsAPartialMethodOnceAsync()
    {
        const string Source = """
        public partial class Sample
        {
            public partial (int, int) {|RUL0005:Get|}();
        }

        public partial class Sample
        {
            public partial (int, int) Get() => (1, 2);
        }
        """;

        await AnalyzerRunner.VerifyAsync<TupleResultAnalyzer>(Source);
    }
}
