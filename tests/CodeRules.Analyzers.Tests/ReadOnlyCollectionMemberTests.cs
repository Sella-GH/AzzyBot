using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ReadOnlyCollectionMemberTests
{
    private static async Task RunAsync(string members, bool isTestProject = false, string declaration = "public class Sample")
    {
        string source = $$"""
            using System;
            using System.Collections;
            using System.Collections.Concurrent;
            using System.Collections.Frozen;
            using System.Collections.Generic;
            using System.Collections.Immutable;
            using System.Collections.ObjectModel;
            using System.Threading.Tasks;

            {{declaration}}
            {
            {{members}}
            }
            """;

        await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>(source, isTestProject: isTestProject);
    }

    [Theory]
    [InlineData("public List<int> {|RUL0003:Get|}() => [];")]
    [InlineData("public int[] {|RUL0003:Get|}() => [];")]
    [InlineData("public string[] {|RUL0003:Get|}() => [];")]
    [InlineData("public int[][] {|RUL0003:Get|}() => [];")]
    [InlineData("public Dictionary<string, int> {|RUL0003:Get|}() => [];")]
    [InlineData("public HashSet<int> {|RUL0003:Get|}() => [];")]
    [InlineData("public ICollection<int> {|RUL0003:Get|}() => throw new NotSupportedException();")]
    [InlineData("public IList<int> {|RUL0003:Get|}() => throw new NotSupportedException();")]
    [InlineData("public IDictionary<string, int> {|RUL0003:Get|}() => throw new NotSupportedException();")]
    [InlineData("public ISet<int> {|RUL0003:Get|}() => throw new NotSupportedException();")]
    [InlineData("public IList {|RUL0003:Get|}() => throw new NotSupportedException();")]
    [InlineData("public IDictionary {|RUL0003:Get|}() => new Hashtable();")]
    [InlineData("public Collection<int> {|RUL0003:Get|}() => [];")]
    [InlineData("public ConcurrentDictionary<string, int> {|RUL0003:Get|}() => [];")]
    [InlineData("public SortedSet<int> {|RUL0003:Get|}() => [];")]
    [InlineData("public List<int>? {|RUL0003:Get|}() => null;")]
    [InlineData("public Task<List<int>> {|RUL0003:GetAsync|}() => Task.FromResult<List<int>>([]);")]
    [InlineData("public ValueTask<int[]> {|RUL0003:GetAsync|}() => new([]);")]
    [InlineData("public async Task<IList<int>> {|RUL0003:GetAsync|}() => await Task.FromResult<IList<int>>([]);")]
    [InlineData("public List<int> {|RUL0003:Items|} { get; } = [];")]
    [InlineData("public int[] {|RUL0003:Items|} { get; set; } = [];")]
    [InlineData("public int[] {|RUL0003:this|}[int index] => [];")]
    [InlineData("public readonly List<int> {|RUL0003:Items|} = [];")]
    [InlineData("public static List<int> {|RUL0003:Items|} = [];")]
    [InlineData("public List<int> {|RUL0003:First|} = [], {|RUL0003:Second|} = [];")]
    [InlineData("protected List<int> {|RUL0003:Items|} { get; } = [];")]
    [InlineData("protected internal List<int> {|RUL0003:Get|}() => [];")]
    [InlineData("public ImmutableArray<int>.Builder {|RUL0003:Get|}() => ImmutableArray.CreateBuilder<int>();")]
    [InlineData("public ImmutableList<int>.Builder {|RUL0003:Get|}() => ImmutableList.CreateBuilder<int>();")]
    [InlineData("public ImmutableDictionary<string, int>.Builder {|RUL0003:Get|}() => ImmutableDictionary.CreateBuilder<string, int>();")]
    [InlineData("public Queue<int> {|RUL0003:Get|}() => [];")]
    [InlineData("public Stack<int> {|RUL0003:Get|}() => [];")]
    [InlineData("public LinkedList<int> {|RUL0003:Get|}() => [];")]
    [InlineData("public ObservableCollection<int> {|RUL0003:Items|} { get; } = [];")]
    [InlineData("public byte[][] {|RUL0003:Get|}() => [];")]
    [InlineData("internal List<int> {|RUL0003:Get|}() => [];")]
    [InlineData("internal int[] {|RUL0003:Items|} { get; } = [];")]
    [InlineData("internal Task<List<int>> {|RUL0003:GetAsync|}() => Task.FromResult<List<int>>([]);")]
    public async Task ReportsAMutableCollectionOnAnExposedMemberAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("public IReadOnlyList<int> Get() => [];")]
    [InlineData("public IReadOnlyCollection<int> Get() => [];")]
    [InlineData("public IReadOnlySet<int> Get() => new HashSet<int>();")]
    [InlineData("public IReadOnlyDictionary<string, int> Get() => new Dictionary<string, int>();")]
    [InlineData("public ReadOnlyCollection<int> Get() => new([]);")]
    [InlineData("public ReadOnlyDictionary<string, int> Get() => new(new Dictionary<string, int>());")]
    [InlineData("public ReadOnlySet<int> Get() => new(new HashSet<int>());")]
    [InlineData("public ImmutableArray<int> Get() => [];")]
    [InlineData("public ImmutableList<int> Get() => [];")]
    [InlineData("public ImmutableDictionary<string, int> Get() => ImmutableDictionary<string, int>.Empty;")]
    [InlineData("public ImmutableHashSet<int> Get() => [];")]
    [InlineData("public FrozenSet<int> Get() => FrozenSet<int>.Empty;")]
    [InlineData("public FrozenDictionary<string, int> Get() => FrozenDictionary<string, int>.Empty;")]
    [InlineData("public ReadOnlyObservableCollection<int> Get() => new(new System.Collections.ObjectModel.ObservableCollection<int>());")]
    [InlineData("public IEnumerable<int> Get() => [];")]
    [InlineData("""public string Get() => "";""")]
    [InlineData("public byte[] Get() => [];")]
    [InlineData("public Task<IReadOnlyList<int>> GetAsync() => Task.FromResult<IReadOnlyList<int>>([]);")]
    [InlineData("public ValueTask<ImmutableArray<int>> GetAsync() => new(ImmutableArray<int>.Empty);")]
    [InlineData("public IAsyncEnumerable<List<int>> Stream() => throw new NotSupportedException();")]
    [InlineData("public Task GetAsync() => Task.CompletedTask;")]
    [InlineData("public int Count { get; }")]
    [InlineData("public IReadOnlyList<int> this[int index] => [];")]
    [InlineData("public static readonly IReadOnlyList<int> Items = [];")]
    [InlineData("public void Set(List<int> items, int[] numbers) { }")]
    [InlineData("public Sample(List<int> items) { }")]
    [InlineData("public event Action<List<int>>? Changed;")]
    public async Task AcceptsAReadOnlyOrUnrelatedMemberAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("private List<int> Get() => [];")]
    [InlineData("private protected List<int> Get() => [];")]
    [InlineData("List<int> Get() => [];")]
    [InlineData("private List<int> Items { get; } = [];")]
    [InlineData("private readonly List<int> _items = [];")]
    [InlineData("private int[] this[int index] => [];")]
    [InlineData("public int Count() { List<int> local = []; return local.Count; }")]
    public async Task DoesNotReportAMemberThatIsNotExposedAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("internal class Sample", "public List<int> {|RUL0003:Get|}() => [];")]
    [InlineData("internal class Sample", "public int[] {|RUL0003:Items|} { get; } = [];")]
    [InlineData("internal class Sample", "protected List<int> {|RUL0003:items|} = [];")]
    [InlineData("internal static class Sample", "public static List<int> {|RUL0003:Get|}() => [];")]
    [InlineData("public class Sample", "private class Inner { public List<int> Get() => []; }")]
    [InlineData("public class Sample", "internal class Inner { public List<int> {|RUL0003:Get|}() => []; }")]
    [InlineData("public class Sample", "private protected class Inner { public List<int> Get() => []; }")]
    public async Task UsesTheEffectiveAccessibilityAsync(string declaration, string member)
        => await RunAsync(member, declaration: declaration);

    [Fact]
    public async Task ReportsAPublicMemberOfAPublicNestedClassAsync()
        => await RunAsync("public class Inner { public List<int> {|RUL0003:Get|}() => []; }");

    [Fact]
    public async Task ReportsAProtectedMemberOfAProtectedNestedClassAsync()
        => await RunAsync("protected class Inner { public List<int> {|RUL0003:Get|}() => []; }");

    [Fact]
    public async Task ReportsAMemberOfAPublicInterfaceAsync()
    {
        const string Source = """
        using System.Collections.Generic;

        public interface ISample
        {
            List<int> {|RUL0003:Get|}();

            int[] {|RUL0003:Items|} { get; }
        }
        """;

        await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>(Source);
    }

    [Fact]
    public async Task DoesNotReportAnOverrideAsync()
    {
        const string Source = """
        using System.Collections.Generic;

        public abstract class Base
        {
            public abstract List<int> {|RUL0003:Get|}();

            public virtual int[] {|RUL0003:Items|} => [];
        }

        public class Derived : Base
        {
            public override List<int> Get() => [];

            public override int[] Items => [];
        }
        """;

        await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>(Source);
    }

    [Fact]
    public async Task DoesNotReportAnInterfaceImplementationAsync()
    {
        const string Source = """
        using System.Collections.Generic;

        public interface ISample
        {
            List<int> {|RUL0003:Get|}();

            int[] {|RUL0003:Items|} { get; }
        }

        public class Implicit : ISample
        {
            public List<int> Get() => [];

            public int[] Items => [];
        }

        public class Explicit : ISample
        {
            List<int> ISample.Get() => [];

            int[] ISample.Items => [];
        }

        public class Inherited : Implicit
        {
        }
        """;

        await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>(Source);
    }

    [Fact]
    public async Task ReportsAMemberThatOnlyLooksLikeAnImplementationAsync()
    {
        const string Source = """
        using System.Collections.Generic;

        public interface ISample
        {
            IReadOnlyList<int> Get();
        }

        public class Implicit : ISample
        {
            public IReadOnlyList<int> Get() => [];

            public List<int> {|RUL0003:Get|}(int count) => [];
        }
        """;

        await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>(Source);
    }

    [Theory]
    [InlineData("public List<int> Get() => [];")]
    [InlineData("public int[] Items { get; } = [];")]
    [InlineData("public Task<List<int>> GetAsync() => Task.FromResult<List<int>>([]);")]
    public async Task DoesNotReportInATestProjectAsync(string member)
        => await RunAsync(member, isTestProject: true);

    [Fact]
    public async Task ReportsWhenTheTestProjectOptionIsMissingAsync()
        => await RunAsync("public List<int> {|RUL0003:Get|}() => [];", isTestProject: false);

    [Fact]
    public async Task DoesNotReportAParameterOrAReturnOfALocalFunctionAsync()
    {
        const string Source = """
            public void Run(List<int> items)
            {
                List<int> Local() => items;
                _ = Local();
            }
        """;

        await RunAsync(Source);
    }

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

    [Theory]
    [InlineData("public record R(List<int> {|RUL0003:Items|});")]
    [InlineData("public record class R(int[] {|RUL0003:Items|});")]
    [InlineData("public record struct R(List<int> {|RUL0003:Items|});")]
    [InlineData("public readonly record struct R(int Id, Dictionary<string, int> {|RUL0003:Map|});")]
    [InlineData("public record R(IReadOnlyList<int> Items);")]
    [InlineData("public record R(ImmutableArray<int> Items);")]
    [InlineData("public record R(int Id);")]
    [InlineData("internal record R(List<int> {|RUL0003:Items|});")]
    [InlineData("public record R(List<int> {|RUL0003:Items|}) { public int Count => 0; }")]
    public async Task AnalysesAPositionalRecordParameterAsync(string declaration)
    {
        string source = $$"""
        using System.Collections.Generic;
        using System.Collections.Immutable;

        {{declaration}}
        """;

        await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>(source);
    }

    [Fact]
    public async Task AnalysesAnExplicitPropertyOfARecordAsAPropertyAsync()
    {
        const string Source = """
        using System.Collections.Generic;

        public record R(List<int> Items)
        {
            public List<int> {|RUL0003:Items|} { get; init; } = Items;
        }
        """;

        await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>(Source);
    }

    [Fact]
    public async Task DoesNotReportARecordParameterThatImplementsAnInterfaceAsync()
    {
        const string Source = """
        using System.Collections.Generic;

        public interface IHasItems
        {
            List<int> {|RUL0003:Items|} { get; }
        }

        public record R(List<int> Items) : IHasItems;
        """;

        await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>(Source);
    }

    [Fact]
    public async Task DoesNotReportARecordParameterInATestProjectAsync()
    {
        const string Source = """
        using System.Collections.Generic;

        public record R(List<int> Items);
        """;

        await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>(Source, isTestProject: true);
    }

    [Theory]
    [InlineData("public static IServices Add(this IServices services) => services;")]
    [InlineData("extension(IServices services) { public IServices Add() => services; }")]
    [InlineData("public static IServices {|RUL0003:Create|}(IServices services) => services;")]
    [InlineData("public static List<int> {|RUL0003:Add|}(this List<int> numbers) => numbers;")]
    [InlineData("public static int[] {|RUL0003:Add|}(this int[] numbers) => numbers;")]
    [InlineData("extension(List<int> numbers) { public List<int> {|RUL0003:Add|}() => numbers; }")]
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
