using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

/// <summary>
/// A pattern makes its comparisons at once, so RUL0002 joins two of them only when no call and no write stands in between.
/// </summary>
public sealed class RelationalPatternWriteTests
{
    [Theory]
    [InlineData("x != 1 && (x = Next()) != 0 && x != 2")]
    [InlineData("x != 1 && x++ != 0 && x != 2")]
    [InlineData("x != 1 && TryNext(out x) && x != 2")]
    [InlineData("x != 1 && (y || TryNext(out x)) && x != 2")]
    [InlineData("x != 1 && reader.Read() && x != 2")]
    [InlineData("x != 1 && new Reader().Kind != 0 && x != 2")]
    [InlineData("captured == 1 || Raise() || captured == 2")]
    [InlineData("_field != 1 && TryNext(out _) && _field != 2")]
    [InlineData("_field != 1 && (_field = 5) != 0 && _field != 2")]
    [InlineData("reader.Kind != 1 && reader.Read() && reader.Kind != 2")]
    public async Task DoesNotReportAChainWithACallOrAWriteInBetweenAsync(string condition)
        => await VerifyAsync(condition);

    [Theory]
    [InlineData("x != 1 && y && x != 2")]
    [InlineData("_field != 1 && y && _field != 2")]
    [InlineData("x != 1 && x != 2 && TryNext(out x)")]
    [InlineData("TryNext(out x) && x != 1 && x != 2")]
    [InlineData("reader.Read() && reader.Kind != 1 && reader.Kind != 2")]
    [InlineData("reader.Read() && x != 1 && x != 2 && reader.Read()")]
    public async Task ReportsAChainWithoutACallOrAWriteInBetweenAsync(string condition)
        => await VerifyAsync($"{{|RUL0002:{condition}|}}");

    [Fact]
    public async Task ReportsEachBoundOfARangeWithACallInBetweenAsync()
        => await VerifyAsync("{|RUL0002:x >= 0|} && TryNext(out x) && {|RUL0002:x <= 10|}");

    private static async Task VerifyAsync(string condition)
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>($$"""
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

                bool M(int x, bool y, Reader reader)
                {
                    int captured = 0;
                    bool z = {{condition}};

                    return z || Raise();

                    bool Raise()
                        => ++captured != 0;
                }
            }
            """);
}
