using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class TestLogicAnalyzerTests
{
    private static async Task RunAsync(string method)
        => await AnalyzerRunner.VerifyAsync<TestLogicAnalyzer>($$"""
            using System;
            using System.Collections.Generic;
            using System.Threading.Tasks;

            using NUnit.Framework;
            using Xunit;

            public sealed class Sample
            {
                private static readonly int[] Values = [1, 2];

                {{method}}

                private static void Check(int value) => GC.KeepAlive(value);

                private static void CheckAll()
                {
                    foreach (int value in Values)
                    {
                        Check(value);
                    }
                }
            }

            namespace Xunit
            {
                public class FactAttribute : Attribute { }

                public sealed class TheoryAttribute : FactAttribute { }
            }

            namespace NUnit.Framework
            {
                public sealed class TestCaseAttribute(int value) : Attribute
                {
                    public int Value { get; } = value;
                }

                public sealed class TestAttribute : Attribute { }

                public sealed class TestCaseSourceAttribute(string source) : Attribute
                {
                    public string Source { get; } = source;
                }

                public sealed class TheoryAttribute : Attribute { }
            }

            namespace UnityEngine.TestTools
            {
                public sealed class UnityTestAttribute : Attribute { }
            }
            """);

    [Theory]
    [InlineData("[Fact] public void Test() { {|RUL0027:for|} (int index = 0; index < 2; index++) { Check(index); } }")]
    [InlineData("[Fact] public void Test() { {|RUL0027:while|} (Values.Length > 2) { Check(1); } }")]
    [InlineData("[Fact] public void Test() { {|RUL0027:do|} { Check(1); } while (Values.Length > 2); }")]
    [InlineData("[Fact] public void Test() { {|RUL0027:switch|} (Values.Length) { case 2: Check(1); break; } }")]
    [InlineData("[TestCase(1)] public void Test(int value) { {|RUL0027:if|} (value > 0) Check(value); }")]
    [InlineData("[Fact] public async Task TestAsync(IAsyncEnumerable<int> values) { await {|RUL0027:foreach|} (int value in values) { Check(value); } }")]
    [InlineData("[Fact] public void Test() { {|RUL0027:foreach|} (int value in Values) { if (value > 1) Check(value); } {|RUL0027:if|} (Values.Length > 1) Check(1); }")]
    [InlineData("[Test] public void Test() { {|RUL0027:if|} (Values.Length > 1) Check(1); }")]
    [InlineData("[TestCaseSource(nameof(Values))] public void Test(int value) { {|RUL0027:if|} (value > 0) Check(value); }")]
    [InlineData("[NUnit.Framework.Theory] public void Test(bool value) { {|RUL0027:if|} (value) Check(1); }")]
    [InlineData("[UnityEngine.TestTools.UnityTest] public void Test() { {|RUL0027:if|} (Values.Length > 1) Check(1); }")]
    [InlineData("[Fact] public void Test() { Action check = (Values.Length > 1) ? () => { {|RUL0027:if|} (Values.Length > 2) Check(1); } : () => { }; check(); }")]
    public async Task ReportsTheOutermostStatementInATestAsync(string method)
        => await RunAsync(method);

    [Fact]
    public async Task DoesNotReportAMethodThatIsNoTestAsync()
        => await RunAsync("[Obsolete] public void Test() { if (Values.Length > 1) Check(1); }");
}
