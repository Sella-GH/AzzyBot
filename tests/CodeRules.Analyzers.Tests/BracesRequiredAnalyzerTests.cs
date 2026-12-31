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
}
