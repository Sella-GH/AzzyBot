using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class TupleResultAnalyzerTests
{
    [Fact]
    public async Task ReportsPublicAndProtectedMethodsThatReturnTuplesAsync()
        => await AnalyzerRunner.VerifyAsync<TupleResultAnalyzer>("""
            public class C
            {
                public (int Id, string Name) {|RUL0005:Get|}() => default;

                protected (int, int) {|RUL0005:Pair|}() => default;

                protected internal static (int, int, int) {|RUL0005:Triple|}() => default;

                public System.ValueTuple<int, int> {|RUL0005:Explicit|}() => default;
            }

            public class Generic<T>
            {
                public (T, int) {|RUL0005:Get|}() => default;
            }
            """);

    [Fact]
    public async Task ReportsNullableAndAsynchronousTupleResultsAsync()
        => await AnalyzerRunner.VerifyAsync<TupleResultAnalyzer>("""
            using System.Collections.Generic;
            using System.Threading.Tasks;

            public class C
            {
                public (int, int)? {|RUL0005:Maybe|}() => null;

                public IAsyncEnumerable<(int, int)> {|RUL0005:Stream|}() => null;

                public Task<(int, int)> {|RUL0005:GetAsync|}() => Task.FromResult((1, 2));

                public ValueTask<(int, string)> {|RUL0005:GetValueAsync|}() => default;
            }
            """);

    [Fact]
    public async Task DoesNotReportOtherReturnTypesAndMembersAsync()
        => await AnalyzerRunner.VerifyAsync<TupleResultAnalyzer>("""
            using System.Collections.Generic;
            using System.Threading.Tasks;

            public class C
            {
                public int Count() => 0;

                public List<(int, int)> Pairs() => [];

                public System.Tuple<int, int> Older() => System.Tuple.Create(1, 2);

                public Task<int> CountAsync() => Task.FromResult(0);

                public (int, int) Property { get; }

                private (int, int) Hidden() => default;

                internal (int, int) Internal() => default;

                private protected (int, int) Shared() => default;

                public int Local()
                {
                    (int, int) Pair() => default;

                    return Pair().Item1;
                }
            }
            """);

    [Fact]
    public async Task ReportsAPartialMethodOnceAsync()
        => await AnalyzerRunner.VerifyAsync<TupleResultAnalyzer>("""
            public partial class C
            {
                public partial (int, int) {|RUL0005:Get|}();
            }

            public partial class C
            {
                public partial (int, int) Get() => default;
            }
            """);

    [Fact]
    public async Task ReportsAPublicMethodOfATypeThatIsNotPublicAsync()
        => await AnalyzerRunner.VerifyAsync<TupleResultAnalyzer>("""
            internal class C
            {
                public (int, int) {|RUL0005:Get|}() => default;

                private class Inner
                {
                    public (int, int) {|RUL0005:Get|}() => default;
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportMethodsOfAFileLocalTypeAsync()
        => await AnalyzerRunner.VerifyAsync<TupleResultAnalyzer>("""
            file class C
            {
                public (int, int) Get() => default;

                public class Inner
                {
                    public (int, int) Get() => default;
                }
            }
            """);

    [Theory]
    [InlineData("True", "public class C { public (int, int) Get() => default; }")]
    [InlineData("false", "public class C { public (int, int) {|RUL0005:Get|}() => default; }")]
    public async Task SkipsAProjectOnlyWhenItsBuildSaysThatItHoldsTestsAsync(string value, string source)
        => await AnalyzerRunner.VerifyTestPropertyAsync<TupleResultAnalyzer>(source, value);

    [Fact]
    public async Task DoesNotReportMethodsThatAnOverrideOrAnInterfaceDictatesAsync()
        => await AnalyzerRunner.VerifyAsync<TupleResultAnalyzer>("""
            public interface IPair
            {
                (int, int) {|RUL0005:Get|}();

                (int, int) {|RUL0005:Other|}();
            }

            public abstract class Base
            {
                public abstract (int, int) {|RUL0005:Make|}();
            }

            public class Derived : Base, IPair
            {
                public override (int, int) Make() => default;

                public (int, int) Get() => default;

                (int, int) IPair.Other() => default;
            }
            """);
}
