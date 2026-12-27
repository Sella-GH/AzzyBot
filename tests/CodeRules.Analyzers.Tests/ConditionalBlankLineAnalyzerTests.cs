using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ConditionalBlankLineAnalyzerTests
{
    private static async Task RunAsync(string members)
        => await AnalyzerRunner.VerifyAsync<ConditionalBlankLineAnalyzer>(AnalyzerRunner.InClass(members));

    [Fact]
    public async Task AStatementFollowedByABlankLineIsNotReportedAsync()
        => await RunAsync("""
            private static string Label(bool isRequired)
            {
                string label = (isRequired)
                    ? "required"
                    : "optional";

                return label;
            }
        """);

    [Fact]
    public async Task AStatementFollowedByAnotherStatementIsReportedAsync()
        => await RunAsync("""
            private static string Label(bool isRequired)
            {
                string label = (isRequired)
                    ? "required"
                    : "optional"{|RUL0009:;|}
                return label;
            }
        """);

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
    public async Task TheLastStatementOfABlockIsNotReportedAsync()
        => await RunAsync("""
            private static string Label(bool isRequired)
            {
                return (isRequired)
                    ? "required"
                    : "optional";
            }
        """);

    [Fact]
    public async Task TheLastStatementOfANestedBlockIsNotReportedAsync()
        => await RunAsync("""
            private static void Run(bool isRequired)
            {
                if (isRequired)
                {
                    Console.WriteLine
                    (
                        (isRequired)
                            ? "required"
                            : "optional"
                    );
                }

                Console.WriteLine("done");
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
    public async Task AConditionalAsAnArgumentIsCheckedAsync()
        => await RunAsync("""
            private static void Run(bool flag)
            {
                Console.WriteLine
                (
                    (flag)
                        ? "yes"
                        : "no"
                ){|RUL0009:;|}
                Console.WriteLine("next");

                Console.WriteLine
                (
                    (flag)
                        ? "yes"
                        : "no"
                );

                Console.WriteLine("next");
            }
        """);

    [Fact]
    public async Task AConditionalInAnExpressionLambdaBelongsToTheStatementAsync()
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
            }
        """);

    [Fact]
    public async Task AConditionalInABlockLambdaBelongsToTheInnerStatementAsync()
        => await RunAsync("""
            private static void Run(bool flag)
            {
                Func<bool, string> action = static value =>
                {
                    string label = (value)
                        ? "yes"
                        : "no";

                    return label;
                };

                Console.WriteLine(action(flag));
            }
        """);

    [Fact]
    public async Task ANestedConditionalIsReportedOnceAsync()
        => await RunAsync("""
            private static void Run(int value)
            {
                string label = (value > 0)
                    ? "positive"
                    : (value < 0)
                        ? "negative"
                        : "zero"{|RUL0009:;|}
                Console.WriteLine(label);
            }
        """);

    [Fact]
    public async Task ASingleLineConditionalIsNotReportedAsync()
        => await RunAsync("""
            private static void Run(bool flag)
            {
                string label = (flag) ? "yes" : "no";
                Console.WriteLine(label);
            }
        """);

    [Fact]
    public async Task AnExpressionBodiedMemberAndInitialisersAreNotCheckedAsync()
        => await RunAsync("""
            private static string Good(bool flag)
                => (flag)
                    ? "yes"
                    : "no";

            private static string Next(bool flag)
                => (flag)
                    ? "yes"
                    : "no";

            private static readonly string Field = (DateTime.Now.Year > 0)
                ? "yes"
                : "no";

            private static readonly string Other = "x";
        """);

    [Fact]
    public async Task AConditionalInTheHeaderOfACompoundStatementIsNotCheckedAsync()
        => await RunAsync("""
            private static void Run(bool flag)
            {
                if ((flag)
                    ? true
                    : false)
                {
                    Console.WriteLine("yes");
                }

                Console.WriteLine("no");
            }
        """);
}
