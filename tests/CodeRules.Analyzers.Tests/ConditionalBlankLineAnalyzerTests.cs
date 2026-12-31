using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ConditionalBlankLineAnalyzerTests
{
    /// <summary>
    /// A line of spaces only, which an editor would trim from the source of a test.
    /// </summary>
    private const string SpacesOnly = "        ";

    private static async Task RunAsync(string members)
        => await AnalyzerRunner.VerifyAsync<ConditionalBlankLineAnalyzer>(AnalyzerRunner.InClass(members));

    [Fact]
    public async Task ALabelledStatementFollowedByAnotherStatementIsReportedAsync()
        => await RunAsync("""
            private static string Label(bool isRequired)
            {
                string label;
            start:
                label = (isRequired)
                    ? "required"
                    : "optional"{|RUL0009:;|}
                if (label.Length is 0)
                    goto start;

                return label;
            }
        """);

    [Fact]
    public async Task AReturnAThrowAndAYieldReturnFollowedByAStatementAreReportedAsync()
        => await RunAsync("""
            private static string Label(bool flag)
            {
                return (flag)
                    ? Text()
                    : "no"{|RUL0009:;|}
                static string Text() => "yes";
            }

            private static void Fail(bool flag)
            {
                throw (flag)
                    ? new InvalidOperationException("Yes.")
                    : new InvalidOperationException("No."){|RUL0009:;|}
                static void Unused() { }
            }

            private static System.Collections.Generic.IEnumerable<string> Labels(bool flag)
            {
                yield return (flag)
                    ? "yes"
                    : "no"{|RUL0009:;|}
                yield return "end";
            }
        """);

    [Fact]
    public async Task OnlyABlankLineSetsTheStatementApartAsync()
        => await RunAsync($$"""
            private static void Run(bool flag)
            {
                string first = (flag)
                    ? "yes"
                    : "no";
            {{SpacesOnly}}
                string second = (flag)
                    ? "yes"
                    : "no"{|RUL0009:;|}
                // The two labels.
                Console.WriteLine(first + second);
            }
        """);

    [Fact]
    public async Task TheHeadOfAnIfAndABodyWithoutBracesAreNotReportedAsync()
        => await RunAsync("""
            private static string Label(bool flag)
            {
                if (string.IsNullOrEmpty((flag)
                    ? "yes"
                    : null))
                {
                    return "empty";
                }
                if (flag)
                    return (flag)
                        ? "yes"
                        : "no";
                return "end";
            }
        """);

    [Fact]
    public async Task TheLastStatementOfASwitchSectionIsNotReportedAsync()
        => await RunAsync("""
            private static string Run(int value, bool flag)
            {
                switch (value)
                {
                    case 0:
                        return (flag)
                            ? "yes"
                            : "no";
                    default:
                        string label = (flag)
                            ? "yes"
                            : "no"{|RUL0009:;|}
                        return label;
                }
            }
        """);

    [Fact]
    public async Task AConditionalInALambdaBelongsToTheNearestStatementAsync()
        => await RunAsync("""
            private static void Run(bool flag)
            {
                Func<bool, string> good = static value => (value)
                    ? "yes"
                    : "no";

                Console.WriteLine(good(flag));

                Func<bool, string> bad = static value => (value)
                    ? "yes"
                    : "no"{|RUL0009:;|}
                Console.WriteLine(bad(flag));

                Action block = () =>
                {
                    string label = (flag)
                        ? "yes"
                        : "no";
                };
                block();
            }
        """);

    [Fact]
    public async Task AStatementWithoutAWrappedConditionalIsNotReportedAsync()
        => await RunAsync("""
            private static void Run(bool flag)
            {
                string label = (flag) ? "yes" : "no";
                Console.WriteLine(
                    label);
                Console.WriteLine(label);
            }
        """);
}
