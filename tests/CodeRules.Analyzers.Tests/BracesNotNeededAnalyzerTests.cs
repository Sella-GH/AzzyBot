using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class BracesNotNeededAnalyzerTests
{
    [Fact]
    public async Task ReportsSingleLineIfBodyWithBracesAsync()
        => await AnalyzerRunner.VerifyAsync<BracesNotNeededAnalyzer>("""
            class C
            {
                void M(bool a)
                {
                    if (a)
                    {|RUL0007:{
                        return;
                    }|}
                }
            }
            """);

    [Fact]
    public async Task ReportsAnIfInsideABracedBodyAsync()
        => await AnalyzerRunner.VerifyAsync<BracesNotNeededAnalyzer>("""
            class C
            {
                void M(bool a, bool b)
                {
                    if (a)
                    {
                        if (b)
                        {|RUL0007:{
                            return;
                        }|}
                    }
                    else
                    {
                        M(a, b);
                    }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportAnIfWhoseConditionSpansSeveralLinesAsync()
        => await AnalyzerRunner.VerifyAsync<BracesNotNeededAnalyzer>("""
            class C
            {
                void M(bool a, bool b)
                {
                    if (a ||
                        b)
                    {
                        return;
                    }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportACommentBetweenTheConditionAndTheBraceAsync()
        => await AnalyzerRunner.VerifyAsync<BracesNotNeededAnalyzer>("""
            class C
            {
                void M(bool a)
                {
                    if (a) // why
                    {
                        return;
                    }

                    if (a) /* why */ { return; }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportAnElseIfChainAsync()
        => await AnalyzerRunner.VerifyAsync<BracesNotNeededAnalyzer>("""
            class C
            {
                void M(bool a, bool b)
                {
                    if (a)
                        return;
                    else if (b)
                    {
                        M(a, b);
                    }

                    if (a)
                    {
                        return;
                    }
                    else if (b)
                    {
                        M(a, b);
                    }
                    else
                    {
                        M(b, a);
                    }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportAMultiLineStatementAsync()
        => await AnalyzerRunner.VerifyAsync<BracesNotNeededAnalyzer>("""
            class C
            {
                void Call(int a, int b) { }

                void M(bool a)
                {
                    if (a)
                    {
                        Call(
                            1,
                            2);
                    }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportABodyWithMoreThanOneStatementAsync()
        => await AnalyzerRunner.VerifyAsync<BracesNotNeededAnalyzer>("""
            class C
            {
                void M(bool a)
                {
                    if (a)
                    {
                        M(a);
                        return;
                    }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportABodyWithACommentAsync()
        => await AnalyzerRunner.VerifyAsync<BracesNotNeededAnalyzer>("""
            class C
            {
                void M(bool a)
                {
                    if (a)
                    {
                        // Nothing left to do.
                        return;
                    }

                    if (a)
                    {
                        return; // Done.
                    }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportABodyWithADirectiveAsync()
        => await AnalyzerRunner.VerifyAsync<BracesNotNeededAnalyzer>("""
            class C
            {
                void M(bool a)
                {
                    if (a)
                    {
            #pragma warning disable CS0162
                        return;
                    }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportANestedIfAsync()
        => await AnalyzerRunner.VerifyAsync<BracesNotNeededAnalyzer>("""
            class C
            {
                void M(bool a, bool b)
                {
                    if (a)
                    {
                        if (b)
                            return;
                    }

                    if (a)
                    {
                        while (b) if (a) return;
                    }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportALocalDeclarationAsync()
        => await AnalyzerRunner.VerifyAsync<BracesNotNeededAnalyzer>("""
            class C
            {
                void M(bool a)
                {
                    if (a)
                    {
                        int x = 1;
                    }

                    if (a)
                    {
                        int Local() => 1;
                    }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportAnEmptyBlockAsync()
        => await AnalyzerRunner.VerifyAsync<BracesNotNeededAnalyzer>("""
            class C
            {
                void M(bool a)
                {
                    if (a)
                    {
                    }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportLoopsAndScopesAsync()
        => await AnalyzerRunner.VerifyAsync<BracesNotNeededAnalyzer>("""
            class C
            {
                void M(bool a)
                {
                    while (a)
                    {
                        M(a);
                    }

                    foreach (char c in "ab")
                    {
                        M(a);
                    }

                    lock (this)
                    {
                        M(a);
                    }
                }
            }
            """);
}
