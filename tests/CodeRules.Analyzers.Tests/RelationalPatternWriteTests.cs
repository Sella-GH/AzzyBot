using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

/// <summary>
/// A pattern makes its comparisons at once, so RUL0002 joins two of them only when no call and no write stands in between.
/// </summary>
public sealed class RelationalPatternWriteTests
{
    [Theory]
    [InlineData("x != 1 && x++ != 0 && x != 2")]
    [InlineData("x != 1 && new Reader().Kind != 0 && x != 2")]
    [InlineData("_field != 1 && (_field = 5) != 0 && _field != 2")]
    [InlineData("x != 1 && ++_field != 0 && x != 2 && --_field != 0 && x != 3 && _field-- != 0 && x != 4 && await pending && x != 5")]
    public async Task DoesNotReportAChainWithACallOrAWriteInBetweenAsync(string condition)
        => await VerifyAsync(condition);

    [Fact]
    public async Task ReportsAChainWithoutACallOrAWriteInBetweenAsync()
        => await VerifyAsync("{|RUL0002:reader.Read() && x != 1 && x != 2 && reader.Read()|}");

    [Fact]
    public async Task ReportsEachBoundOfARangeWithACallInBetweenAsync()
        => await VerifyAsync("{|RUL0002:x >= 0|} && TryNext(out x) && {|RUL0002:x <= 10|}");

    private static async Task VerifyAsync(string condition)
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>($$"""
            using System.Threading.Tasks;

            class Reader
            {
                public int Kind { get; private set; }

                public bool Read()
                    => ++Kind != 0;
            }

            class C
            {
                int _field;

                int Next()
                    => ++_field;

                bool TryNext(out int value)
                    => (value = Next()) != 0;

                async Task<bool> M(int x, Reader reader, Task<bool> pending)
                    => {{condition}};
            }
            """);
}
