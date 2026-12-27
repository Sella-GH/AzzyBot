using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ReadOnlyCollectionAnalyzerTests
{
    [Fact]
    public async Task ReportsMutableCollectionsInPublicMembersAsync()
        => await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>("""
            using System.Collections.Generic;

            public class C
            {
                public List<int> {|RUL0003:Numbers|} { get; }

                public Dictionary<string, int> {|RUL0003:Map|};

                public string[] {|RUL0003:Names|} { get; }

                public HashSet<string> {|RUL0003:Create|}() => [];
            }
            """);

    [Fact]
    public async Task ReportsInternalMembersAndLooksThroughTaskAsync()
        => await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>("""
            using System.Collections.Generic;
            using System.Threading.Tasks;

            internal class C
            {
                internal int[] {|RUL0003:Numbers|}() => [];

                public Task<List<int>> {|RUL0003:GetAsync|}() => Task.FromResult(new List<int>());

                public ValueTask<Dictionary<string, int>> {|RUL0003:GetMapAsync|}() => default;

                protected internal Stack<int> {|RUL0003:Pile|} { get; }
            }
            """);

    [Fact]
    public async Task ReportsInNestedGenericAndPartialTypesAsync()
        => await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>("""
            using System.Collections.Generic;

            public partial class Outer<T>
            {
                public class Inner
                {
                    public List<T> {|RUL0003:Items|} { get; }
                }
            }

            public partial class Outer<T>
            {
                public T[] {|RUL0003:Values|} { get; }
            }
            """);

    [Fact]
    public async Task DoesNotReportReadOnlyInterfacesAndBinaryDataAsync()
        => await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>("""
            using System.Collections.Generic;
            using System.Threading.Tasks;

            public class C
            {
                public IReadOnlyList<int> Numbers { get; }

                public IReadOnlyDictionary<string, int> Map { get; }

                public Task<IReadOnlyList<int>> GetAsync() => Task.FromResult<IReadOnlyList<int>>([]);

                public byte[] Payload { get; }

                public IEnumerable<int> Sequence() => [];
            }
            """);

    [Fact]
    public async Task DoesNotReportMembersOutsideTheSurfaceAsync()
        => await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>("""
            using System.Collections.Generic;

            public class C
            {
                private List<int> _numbers = [];

                private protected int[] Hidden { get; }

                protected List<int> {|RUL0003:Derived|} { get; }

                private class Inner
                {
                    public List<int> Numbers { get; }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportAnalysedMembersOfTestProjectsAsync()
        => await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>
        (
            """
            using System.Collections.Generic;

            public class C
            {
                public List<int> Numbers { get; }
            }
            """,
            isTestProject: true
        );

    [Fact]
    public async Task DoesNotReportMembersThatAnOverrideOrAnInterfaceDictatesAsync()
        => await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>("""
            using System.Collections.Generic;

            public interface IHasNumbers
            {
                List<int> {|RUL0003:Numbers|} { get; }

                List<int> {|RUL0003:Names|}();
            }

            public abstract class Base
            {
                public abstract List<int> {|RUL0003:Items|} { get; }
            }

            public class Derived : Base, IHasNumbers
            {
                public override List<int> Items { get; }

                public List<int> Numbers { get; }

                List<int> IHasNumbers.Names() => [];
            }
            """);

    [Fact]
    public async Task DoesNotReportSettablePropertiesOfTypesThatTheJsonContextFillsAsync()
        => await AnalyzerRunner.VerifyAsync<ReadOnlyCollectionAnalyzer>("""
            using System.Collections.Generic;
            using System.Text.Json.Serialization;

            public class Filled
            {
                public List<int> Numbers { get; set; }

                public List<int> {|RUL0003:Fixed|} { get; }

                public List<int> {|RUL0003:Hidden|} { get; private set; }
            }

            public class Constructed
            {
                [JsonConstructor]
                public Constructed()
                {
                }

                public List<int> {|RUL0003:Numbers|} { get; init; }
            }

            public class Unregistered
            {
                public List<int> {|RUL0003:Numbers|} { get; set; }
            }

            [JsonSerializable(typeof(Filled))]
            [JsonSerializable(typeof(Constructed))]
            internal abstract partial class Context : JsonSerializerContext
            {
                protected Context()
                    : base(null)
                {
                }
            }
            """);
}
