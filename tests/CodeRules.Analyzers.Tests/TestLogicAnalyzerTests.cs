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
            }
            """);

    [Theory]
    [InlineData("[Fact] public void Test() { {|RUL0027:if|} (Values.Length > 1) Check(1); }")]
    [InlineData("[Fact] public void Test() { {|RUL0027:foreach|} (int value in Values) { Check(value); } }")]
    [InlineData("[Fact] public void Test() { {|RUL0027:for|} (int index = 0; index < 2; index++) { Check(index); } }")]
    [InlineData("[Fact] public void Test() { {|RUL0027:while|} (Values.Length > 2) { Check(1); } }")]
    [InlineData("[Fact] public void Test() { {|RUL0027:do|} { Check(1); } while (Values.Length > 2); }")]
    [InlineData("[Fact] public void Test() { {|RUL0027:switch|} (Values.Length) { case 2: Check(1); break; } }")]
    [InlineData("[Theory] public void Test(bool isSet) { {|RUL0027:if|} (isSet) { Check(1); } else if (Values.Length > 1) { Check(2); } }")]
    [InlineData("[TestCase(1)] public void Test(int value) { {|RUL0027:if|} (value > 0) Check(value); }")]
    [InlineData("[Fact] public async Task TestAsync(IAsyncEnumerable<int> values) { await {|RUL0027:foreach|} (int value in values) { Check(value); } }")]
    [InlineData("[Fact] public void Test() { Action run = () => { {|RUL0027:if|} (Values.Length > 1) Check(1); }; run(); }")]
    [InlineData("[Fact] public void Test() { {|RUL0027:foreach|} (int value in Values) { if (value > 1) Check(value); } {|RUL0027:if|} (Values.Length > 1) Check(1); }")]
    public async Task ReportsTheOutermostStatementInATestAsync(string method)
        => await RunAsync(method);

    [Theory]
    [InlineData("[Fact] public void Test() => CheckAll();")]
    [InlineData("[Fact] public void Test() { CheckAll(); Array.ForEach(Values, Check); }")]
    [InlineData("[Theory] public void Test(bool isSet) { Check(isSet ? 1 : 2); }")]
    [InlineData("[Obsolete] public void Test() { if (Values.Length > 1) Check(1); }")]
    public async Task DoesNotReportAHelperOrATestWithoutLogicAsync(string method)
        => await RunAsync(method);
}
