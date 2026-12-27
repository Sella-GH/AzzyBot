using System.Threading.Tasks;

using Microsoft.CodeAnalysis;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ConditionalBlankLineTopLevelTests
{
    /// <summary>
    /// Runs the analyser over a program, because only a program may hold top-level statements.
    /// </summary>
    private static async Task VerifyAsync(string source)
        => await AnalyzerRunner.VerifyAsync<ConditionalBlankLineAnalyzer>(source, outputKind: OutputKind.ConsoleApplication);

    [Fact]
    public async Task ATopLevelStatementFollowedByAnotherStatementIsReportedAsync()
        => await VerifyAsync("""
            using System;

            bool flag = Console.ReadLine() is null;
            string label = (flag)
                ? "yes"
                : "no"{|RUL0009:;|}
            Console.WriteLine(label);
            """);

    [Fact]
    public async Task TheLastTopLevelStatementIsNotReportedAsync()
        => await VerifyAsync("""
            using System;

            bool flag = Console.ReadLine() is null;
            Console.WriteLine
            (
                (flag)
                    ? "yes"
                    : "no"
            );

            internal sealed class Marker;
            """);
}
