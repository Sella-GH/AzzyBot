using System;
using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ConditionalLayoutAnalyzerTests
{
    private const string Long = """
        "a text that is so long that the two branches do not fit together on one line"
        """;

    private static async Task RunAsync(string members)
        => await AnalyzerRunner.VerifyAsync<ConditionalLayoutAnalyzer>(AnalyzerRunner.InClass(members).Replace("LONG", Long, StringComparison.Ordinal));

    [Fact]
    public async Task AShortConditionalOnOneLineIsNotReportedAsync()
        => await RunAsync("""
            private static string Label(bool isRequired)
            {
                string label = (isRequired) ? "required" : "optional";
                return label;
            }
        """);

    [Theory]
    [InlineData("""
            private static string Label(bool isRequired)
            {
                string label = (isRequired)
                    {|RUL0008:?|} "required"
                    : "optional";

                return label;
            }
        """)]
    [InlineData("""
            private static string Label(bool isRequired)
            {
                string label = (isRequired) {|RUL0008:?|}
                    "required" :
                    "optional";

                return label;
            }
        """)]
    [InlineData("""
            private static string Label(bool isRequired)
            {
                string label = (isRequired) {|RUL0008:?|} "required"
                    : "optional";

                return label;
            }
        """)]
    public async Task AWrappedConditionalThatFitsIsReportedOnceAsync(string members)
        => await RunAsync(members);

    [Fact]
    public async Task ALongConditionalOverThreeLinesIsNotReportedAsync()
        => await RunAsync("""
            private static string Label(bool isRequired)
            {
                string label = (isRequired)
                    ? LONG
                    : "optional";

                return label;
            }
        """);

    [Fact]
    public async Task ALongConditionalOnOneLineIsReportedAtBothTokensAsync()
        => await RunAsync("""
            private static string Label(bool isRequired)
            {
                string label = (isRequired) {|RUL0008:?|} LONG {|RUL0008::|} "optional";

                return label;
            }
        """);

    [Fact]
    public async Task ALongConditionalWithATrailingTokenIsReportedAtThatTokenAsync()
        => await RunAsync("""
            private static string Label(bool isRequired)
            {
                string first = (isRequired)
                    ? LONG {|RUL0008::|} "optional";

                string second = (isRequired) {|RUL0008:?|}
                    LONG
                    : "optional";

                return first + second;
            }
        """);

    [Theory]
    [InlineData(120, true)]
    [InlineData(121, false)]
    public async Task TheLimitCountsTheWholeLineAsync(int length, bool fits)
    {
        // The line is `    private static string Label(bool flag) => (flag) ? "<text>" : "no";` and the text fills it up to the length.
        const string Start = "    private static string Label(bool flag) => (flag)";
        const string End = """ : "no";""";
        string text = new('x', length - $"""{Start} ? ""{End}""".Length);
        string marked = (fits)
            ? $"{Start}\r\n        {{|RUL0008:?|}} \"{text}\"\r\n        : \"no\";"
            : $"{Start}\r\n        ? \"{text}\"\r\n        : \"no\";";

        string joined = (fits)
            ? $"""{Start} ? "{text}"{End}"""
            : $$"""{{Start}} {|RUL0008:?|} "{{text}}" {|RUL0008::|} "no";""";

        await RunAsync($"{marked}\r\n\r\n{joined.Replace("Label", "Other", StringComparison.Ordinal)}");
    }

    [Fact]
    public async Task ANestedConditionalIsNeverOnOneLineAsync()
        => await RunAsync("""
            private static string Label(int value)
            {
                string good = (value > 0)
                    ? "positive"
                    : (value < 0)
                        ? "negative"
                        : "zero";

                string bad = (value > 0)
                    ? "positive"
                    : (value < 0) {|RUL0008:?|} "negative" {|RUL0008::|} "zero";

                string argument = (value > 0)
                    ? "positive"
                    : string.Concat("a", (value < 0) {|RUL0008:?|} "negative" {|RUL0008::|} "zero");

                return good + bad + argument;
            }
        """);

    [Fact]
    public async Task AConditionalInALambdaIsNotNestedInTheOneAroundItAsync()
        => await RunAsync("""
            private static Func<bool, string> Pick(bool outer)
                => (outer)
                    ? static flag => (flag) ? "yes" : "no"
                    : static flag => LONG;
        """);

    [Fact]
    public async Task AConditionalThatCannotBeJoinedKeepsItsLinesAsync()
        => await RunAsync(""""
            private static string Label(bool flag)
            {
                string commented = (flag)
                    ? "yes" // The reason for the first branch.
                    : "no";

                string multiLine = (flag)
                    ? """
                      yes
                      """
                    : "no";

                return commented + multiLine;
            }
        """");

    [Theory]
    [InlineData("""
            private static string Good(bool flag)
                => (flag) ? "yes" : "no";

            private static string Bad(bool flag)
                => (flag)
                    {|RUL0008:?|} "yes"
                    : "no";
        """)]
    [InlineData("""
            private static readonly Func<bool, string> Good = static flag => (flag) ? "yes" : "no";

            private static readonly Func<bool, string> Bad = static flag => (flag)
                {|RUL0008:?|} "yes"
                : "no";
        """)]
    [InlineData("""
            private static void Run(bool flag)
            {
                Console.WriteLine((flag) ? "yes" : "no");

                Console.WriteLine
                (
                    (flag)
                        {|RUL0008:?|} "yes"
                        : "no"
                );
            }
        """)]
    public async Task AConditionalInAnExpressionBodyALambdaOrAnArgumentIsCheckedAsync(string members)
        => await RunAsync(members);

    [Fact]
    public async Task AConditionalInAnInterpolationHoleIsMeasuredWithTheWholeLineAsync()
        => await RunAsync("""
            private static string Good(bool flag)
                => $"value: {((flag) ? "yes" : "no")}";

            private static string Bad(bool flag)
                => LONG + $"value: {((flag) {|RUL0008:?|} "yes" {|RUL0008::|} "no")}";
        """);

    [Fact]
    public async Task AConditionalReferenceExpressionIsCheckedAsync()
        => await RunAsync("""
            private static ref int Good(bool flag, ref int first, ref int second)
            {
                return ref (flag) ? ref first : ref second;
            }

            private static ref int Bad(bool flag, ref int first, ref int second)
            {
                return ref (flag)
                    {|RUL0008:?|} ref first
                    : ref second;
            }
        """);
}
