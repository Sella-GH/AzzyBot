using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class BracesRequiredAnalyzerTests
{
    [Fact]
    public async Task ReportsMultiLineIfBodyWithoutBracesAsync()
        => await AnalyzerRunner.VerifyAsync<BracesRequiredAnalyzer>("""
            class C
            {
                void Call(int a, int b) { }

                void M(bool a)
                {
                    if (a)
                        {|RUL0001:Call(
                            1,
                            2);|}
                }
            }
            """);

    [Fact]
    public async Task ReportsBracelessBranchesOfAnIfChainWithBracesAsync()
        => await AnalyzerRunner.VerifyAsync<BracesRequiredAnalyzer>("""
            class C
            {
                void M(bool a, bool b)
                {
                    if (a)
                    {
                        return;
                    }
                    else if (b)
                        {|RUL0001:M(a, b);|}
                    else
                        {|RUL0001:M(b, a);|}

                    if (a)
                        {|RUL0001:M(a, b);|}
                    else
                    {
                        return;
                    }
                }
            }
            """);

    [Fact]
    public async Task ReportsElseIfBranchOnlyOnceAsync()
        => await AnalyzerRunner.VerifyAsync<BracesRequiredAnalyzer>("""
            class C
            {
                void M(bool a, bool b, bool c)
                {
                    if (a)
                    {
                        return;
                    }
                    else if (b)
                    {
                        return;
                    }
                    else if (c)
                        {|RUL0001:M(a, b, c);|}
                }
            }
            """);

    [Theory]
    [InlineData("for (int i = 0; i < 2; i++)")]
    [InlineData("foreach (int i in new int[2])")]
    [InlineData("while (a)")]
    [InlineData("lock (this)")]
    [InlineData("using (System.IO.Stream s = System.IO.Stream.Null)")]
    public async Task ReportsMultiLineBodyOfLoopsAndScopesAsync(string header)
        => await AnalyzerRunner.VerifyAsync<BracesRequiredAnalyzer>($$"""
            class C
            {
                void Call(int a, int b) { }

                void M(bool a)
                {
                    {{header}}
                        {|RUL0001:Call(
                            1,
                            2);|}
                }
            }
            """);

    [Fact]
    public async Task ReportsMultiLineBodyOfDoAsync()
        => await AnalyzerRunner.VerifyAsync<BracesRequiredAnalyzer>("""
            class C
            {
                void Call(int a, int b) { }

                void M(bool a)
                {
                    do
                        {|RUL0001:Call(
                            1,
                            2);|}
                    while (a);
                }
            }
            """);

    [Fact]
    public async Task ReportsNestedBracelessStatementOnceAsync()
        => await AnalyzerRunner.VerifyAsync<BracesRequiredAnalyzer>("""
            class C
            {
                void M(bool a, bool b)
                {
                    foreach (int i in new int[2])
                        {|RUL0001:if (a)
                            M(a, b);|}
                }
            }
            """);

    [Theory]
    [InlineData("for (int i = 0; i < 2; i++)")]
    [InlineData("foreach (int i in new int[2])")]
    [InlineData("while (a)")]
    [InlineData("lock (this)")]
    [InlineData("using (System.IO.Stream s = System.IO.Stream.Null)")]
    public async Task ReportsSingleLineBodyOfLoopsAndScopesAsync(string header)
        => await AnalyzerRunner.VerifyAsync<BracesRequiredAnalyzer>($$"""
            class C
            {
                void M(bool a)
                {
                    {{header}}
                        {|RUL0001:M(a);|}

                    {{header}} {|RUL0001:M(a);|}
                }
            }
            """);

    [Fact]
    public async Task ReportsSingleLineBodyOfDoAsync()
        => await AnalyzerRunner.VerifyAsync<BracesRequiredAnalyzer>("""
            class C
            {
                void M(bool a)
                {
                    do
                        {|RUL0001:M(a);|}
                    while (a);
                }
            }
            """);

    [Fact]
    public async Task ReportsEveryBranchOfAnIfChainWithoutBracesAsync()
        => await AnalyzerRunner.VerifyAsync<BracesRequiredAnalyzer>("""
            class C
            {
                void M(bool a, bool b)
                {
                    if (a)
                        {|RUL0001:return;|}
                    else if (b)
                        {|RUL0001:M(a, b);|}
                    else
                        {|RUL0001:M(b, a);|}
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportTheSingleLineBodyOfAnIfWithoutElseAsync()
        => await AnalyzerRunner.VerifyAsync<BracesRequiredAnalyzer>("""
            class C
            {
                void M(bool a, bool b)
                {
                    if (a) return;

                    if (b)
                        M(a, b);
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportBodiesWithBracesAsync()
        => await AnalyzerRunner.VerifyAsync<BracesRequiredAnalyzer>("""
            class C
            {
                void M(bool a, bool b)
                {
                    if (a)
                    {
                        M(
                            a,
                            b);
                    }
                    else
                    {
                        M(b, a);
                    }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportStackedUsingStatementsAsync()
        => await AnalyzerRunner.VerifyAsync<BracesRequiredAnalyzer>("""
            class C
            {
                void M()
                {
                    using (System.IO.Stream first = System.IO.Stream.Null)
                    using (System.IO.Stream second = System.IO.Stream.Null)
                    {
                        first.Flush();
                        second.Flush();
                    }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportGeneratedCodeAsync()
        => await AnalyzerRunner.VerifyAsync<BracesRequiredAnalyzer>("""
            // <auto-generated/>
            class C
            {
                void Call(int a, int b) { }

                void M(bool a)
                {
                    if (a)
                        Call(
                            1,
                            2);
                }
            }
            """);
}
