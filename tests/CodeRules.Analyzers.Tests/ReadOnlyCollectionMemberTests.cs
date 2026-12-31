using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ReadOnlyCollectionMemberTests
{
    private static async Task RunAsync(string member)
    {
        string source = $$"""
            using System;
            using System.Collections;
            using System.Collections.Frozen;
            using System.Collections.Generic;
            using System.Collections.Immutable;
            using System.Collections.ObjectModel;

            public class Sample
            {
                {{member}}
            }
            """;

        await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>(source);
    }

    [Theory]
    [InlineData("public ICollection<int> {|RUL0003:Get|}() => throw new NotSupportedException();")]
    [InlineData("public IList {|RUL0003:Get|}() => throw new NotSupportedException();")]
    [InlineData("public IDictionary {|RUL0003:Get|}() => new Hashtable();")]
    [InlineData("public ImmutableArray<int>.Builder {|RUL0003:Get|}() => ImmutableArray.CreateBuilder<int>();")]
    [InlineData("public Queue<int> {|RUL0003:Get|}() => [];")]
    [InlineData("public int[][] {|RUL0003:Get|}() => [];")]
    [InlineData("public int[] {|RUL0003:this|}[int index] => [];")]
    [InlineData("public static List<int> {|RUL0003:Items|} = [];")]
    [InlineData("public static int[] operator {|RUL0003:+|}(Sample left, Sample right) => [];")]
    public async Task ReportsAMutableCollectionOnAnExposedMemberAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("public ReadOnlyDictionary<string, int> Get() => new(new Dictionary<string, int>());")]
    [InlineData("public ReadOnlySet<int> Get() => new(new HashSet<int>());")]
    [InlineData("public ImmutableArray<int> Get() => [];")]
    [InlineData("public FrozenSet<int> Get() => FrozenSet<int>.Empty;")]
    [InlineData("public ReadOnlyObservableCollection<int> Get() => new(new System.Collections.ObjectModel.ObservableCollection<int>());")]
    [InlineData("public T Get<T>() => default;")]
    public async Task AcceptsAMemberThatExposesNoMutableCollectionAsync(string member)
        => await RunAsync(member);

    [Fact]
    public async Task NamesAnImmutableTypeForAConversionAsync()
        => await AnalyzerRunner.VerifyMessageAsync<ReadOnlyCollectionAnalyzer>
        (
            """
            public class Sample
            {
                public static implicit operator {|#0:int[]|}(Sample value) => [];
            }
            """,
            DiagnosticIds.ReadOnlyCollection,
            "'implicit operator int[]' exposes the mutable type 'int[]', use an immutable type such as ImmutableArray<T> or ImmutableDictionary<TKey, TValue>"
        );

    [Fact]
    public async Task DoesNotReportAnOperatorThatHasToReturnItsOwnTypeAsync()
        => await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>("""
            using System.Collections.Generic;
            using System.Threading.Tasks;

            public class Sample : List<int>
            {
                public static Sample operator ++(Sample value) => value;

                public static Sample operator --(Sample value) => value;

                public static Sample operator checked ++(Sample value) => value;

                public static Sample operator checked --(Sample value) => value;

                public static explicit operator Sample(int value) => [value];

                public static implicit operator {|RUL0003:Task<Sample>|}(Sample value) => Task.FromResult(value);

                public static Sample operator {|RUL0003:+|}(Sample left, Sample right) => left;
            }
            """);

    [Fact]
    public async Task ReportsAPartialMemberOnceAsync()
    {
        const string Source = """
        using System.Collections.Generic;

        public partial class Sample
        {
            public partial List<int> {|RUL0003:Get|}();

            public partial List<int> {|RUL0003:Items|} { get; }
        }

        public partial class Sample
        {
            public partial List<int> Get() => [];

            public partial List<int> Items => [];
        }
        """;

        await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>(Source);
    }

    [Fact]
    public async Task ReportsAPositionalRecordParameterAsync()
        => await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>("""
            using System.Collections.Generic;

            public record R(List<int> {|RUL0003:Items|});
            """);

    [Theory]
    [InlineData("public static IServices Add(this IServices services) => services;")]
    [InlineData("extension(IServices services) { public IServices Add() => services; }")]
    [InlineData("public static IServices {|RUL0003:Create|}(IServices services) => services;")]
    [InlineData("public static List<int> {|RUL0003:Add|}(this List<int> numbers) => numbers;")]
    public async Task DoesNotReportAnExtensionThatReturnsTheObjectItExtendsAsync(string member)
    {
        string source = $$"""
        using System.Collections.Generic;

        public interface IServices : IList<string>;

        public static class Extensions
        {
            {{member}}
        }
        """;

        await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>(source);
    }
}
