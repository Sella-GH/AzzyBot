using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ProcessStateAnalyzerTests
{
    private const string Change = "Environment.CurrentDirectory = Environment.SystemDirectory";

    private static async Task RunAsync(string type, string assembly = "")
        => await AnalyzerRunner.VerifyAsync<ProcessStateAnalyzer>($$"""
            using System;
            using System.Globalization;
            using System.IO;

            using Xunit;

            {{assembly}}

            {{type}}

            [Obsolete]
            [CollectionDefinition("Alone", DisableParallelization = true)]
            public sealed class AloneCollection { }

            [CollectionDefinition("Shared")]
            public sealed class SharedCollection { }

            namespace Elsewhere
            {
                public sealed class CollectionAttribute(string name) : Attribute { public string Name => name; }

                [CollectionDefinition(DisableParallelization = true)]
                public sealed class NamelessCollection { }
            }

            namespace Xunit
            {
                public class FactAttribute : Attribute { }
                public sealed class TheoryAttribute : FactAttribute { }

                public class CollectionAttribute : Attribute
                {
                    public CollectionAttribute(string name) => Name = name;

                    public CollectionAttribute(Type type) => Name = type.Name;

                    public string Name { get; }
                }

                public sealed class CollectionAttribute<T>() : CollectionAttribute(typeof(T));

                public sealed class CollectionDefinitionAttribute : Attribute
                {
                    public CollectionDefinitionAttribute() { }

                    public CollectionDefinitionAttribute(string name) => Name = name;

                    public string Name { get; }

                    public bool DisableParallelization { get; set; }
                }

                [AttributeUsage(AttributeTargets.Assembly)]
                public sealed class CollectionBehaviorAttribute : Attribute
                {
                    public bool DisableTestParallelization { get; set; }
                }
            }
            """);

    [Theory]
    [InlineData("""Directory.SetCurrentDirectory("data")""")]
    [InlineData("""Environment.SetEnvironmentVariable("NAME", "value")""")]
    [InlineData("CultureInfo.DefaultThreadCurrentCulture = CultureInfo.InvariantCulture")]
    [InlineData("CultureInfo.DefaultThreadCurrentUICulture = CultureInfo.InvariantCulture")]
    public async Task ReportsAChangeOfTheProcessAsync(string change)
        => await RunAsync($$"""public sealed class Tests { [Fact] public void Test() { {|RUL0026:{{change}}|}; } }""");

    [Theory]
    [InlineData("""[Collection("Shared")] public sealed class Tests { [Fact] public void Test() => {|RUL0026:Environment.CurrentDirectory = "data"|}; }""")]
    [InlineData("""[Collection(typeof(SharedCollection))] public sealed class Tests { [Fact] public void Test() => {|RUL0026:Environment.CurrentDirectory = "data"|}; }""")]
    [InlineData("""[Elsewhere.Collection("Alone")] public sealed class Tests { [Fact] public void Test() => {|RUL0026:Environment.CurrentDirectory = "data"|}; }""")]
    public async Task ReportsAClassWhoseCollectionRunsBesideOthersAsync(string type)
        => await RunAsync(type);

    [Theory]
    [InlineData("""[Collection<Elsewhere.NamelessCollection>] public sealed class Tests { [Fact] public void Test() => Environment.CurrentDirectory = "data"; }""")]
    [InlineData("""[Obsolete, Collection("Alone")] public abstract class Base { } public sealed class Tests : Base { [Fact] public void Test() => Environment.CurrentDirectory = "data"; }""")]
    [InlineData("""public sealed class Fixture { public Fixture() => Environment.CurrentDirectory = "data"; }""")]
    [InlineData("public sealed class Tests { [Fact] public void Test() => CultureInfo.CurrentCulture = CultureInfo.InvariantCulture; }")]
    [InlineData("public sealed class Tests { [Fact] public void Test() => GC.KeepAlive(Environment.CurrentDirectory); }")]
    public async Task DoesNotReportAClassThatRunsAloneOrChangesNothingSharedAsync(string type)
        => await RunAsync(type);

    [Fact]
    public async Task DoesNotReportAnAssemblyWithoutParallelTestsAsync()
        => await RunAsync($$"""public sealed class Tests { [Fact] public void Test() => {{Change}}; }""", "[assembly: CollectionBehavior(DisableTestParallelization = true)]");

    [Fact]
    public async Task ReportsAnAssemblyThatLeavesItsTestsParallelAsync()
        => await RunAsync($$"""public sealed class Tests { [Fact] public void Test() => {|RUL0026:{{Change}}|}; }""", "[assembly: CollectionBehavior(DisableTestParallelization = false)]");

    [Fact]
    public async Task DoesNotReportATestProjectWithoutXunitAsync()
        => await AnalyzerRunner.VerifyAsync<ProcessStateAnalyzer>("""
            using System;

            using NUnit.Framework;

            public sealed class Tests
            {
                [Test]
                public void Test() => Environment.CurrentDirectory = "data";
            }

            namespace NUnit.Framework
            {
                public sealed class TestAttribute : Attribute { }
            }
            """);
}
