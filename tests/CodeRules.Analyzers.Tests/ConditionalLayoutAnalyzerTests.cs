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
    public async Task TheLineCountsItsIndentationAndNoCommentAboveItAsync()
        => await RunAsync("""
            private static string Label(bool flag)
                => string.Concat("a",
                                        (flag) {|RUL0008:?|} LONG {|RUL0008::|} "none");

            private static string Other(bool flag)
                => string.Concat("a",
                    // The comment above this short conditional is long, and neither its length nor its text counts.
                    (flag)
                        {|RUL0008:?|} "yes"
                        : "no");
        """);

    [Fact]
    public async Task AConditionalInALambdaIsNotNestedInTheOneAroundItAsync()
        => await RunAsync("""
            private static Func<bool, string> Pick(bool outer)
                => (outer)
                    ? static flag => (flag) ? "yes" : "no"
                    : static flag => LONG;

            private static Func<bool, string> Choose(bool outer)
                => (outer) ? static flag => (flag) ? "yes" : "no" : static flag => "none";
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

                string condition = (flag
                    || Console.IsInputRedirected)
                    ? "yes"
                    : "no";

                string branch = (flag)
                    ? "yes"
                    : string.Concat("n",
                        "o");

                return commented + multiLine + condition + branch;
            }
        """");
}
