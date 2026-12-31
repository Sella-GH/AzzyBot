using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class RelationalPatternAnalyzerTests
{
    [Theory]
    [InlineData("(0 <= x) && 10 >= x")]
    [InlineData("x < 0 || x > 10")]
    [InlineData("0 < x && x < Max")]
    [InlineData("10 > x && x > 0")]
    [InlineData("s == nameof(x) || s == nameof(Max)")]
    public async Task ReportsComparisonChainsOfOneValueAsync(string condition)
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>($$"""
            class C
            {
                const int Max = 10;

                bool M(int x, string s)
                    => {|RUL0002:{{condition}}|};
            }
            """);

    [Fact]
    public async Task ReportsAChainWhoseConstantsTheTypeOfTheValueTakesAsync()
        => await VerifyChainAsync("""
        {|RUL0002:s == "a" || s == "b"|}
        """);

    [Theory]
    [InlineData("d == double.NaN || d == 1.0")]
    [InlineData("""
        o == "a" || o == "b"
        """)]
    [InlineData("wrapped == 1 || wrapped == 2")]
    [InlineData("float.NaN == f || 1 == f")]
    [InlineData("""
        span == "a" || span == "b"
        """)]
    public async Task DoesNotReportAChainThatAPatternCannotExpressAsync(string condition)
        => await VerifyChainAsync(condition);

    [Fact]
    public async Task ReportsChainWithAnUnrelatedOperandAndReportsOnlyOnceAsync()
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>("""
            class C
            {
                bool M(int x, bool y, int z)
                    => {|RUL0002:y && x >= 0 && x <= 10 && z >= 0 && z <= 10|};
            }
            """);

    [Theory]
    [InlineData("{|RUL0002:x >= 0 && x <= 10|} || y == 1")]
    [InlineData("{|RUL0002:x >= 0|} & {|RUL0002:x <= 10|}")]
    [InlineData("{|RUL0002:f >= 0f|} && f <= 0.1")]
    [InlineData("{|RUL0002:rows[0].Length >= 1|} && {|RUL0002:rows[0].Length <= 10|}")]
    [InlineData("(x % 10) == 1 || (x % 10) == 2")]
    [InlineData("y == x || c == x")]
    [InlineData("x == 1 || X == 2")]
    public async Task ReportsOnlyTheComparisonsThatAChainJoinsAsync(string condition)
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>($$"""
            class C
            {
                int X { get; }

                bool M(int x, int y, char c, float f, int[][] rows)
                    => {{condition}};
            }
            """);

    [Fact]
    public async Task ReportsMemberAccessAndEnumConstantsAsync()
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>("""
            enum Kind { A, B, C }

            class C
            {
                Kind Current { get; }

                bool M()
                    => {|RUL0002:this.Current == Kind.A || this.Current == Kind.B|};
            }
            """);

    [Theory]
    [InlineData("x == 1 && x == 2")]
    [InlineData("x != 1 || x != 2")]
    public async Task DoesNotReportOtherComparisonsAsync(string condition)
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>($$"""
            class C
            {
                bool M(int x)
                {
                    bool z = {{condition}};

                    return z;
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportChainsOfValuesWithSideEffectsOrNullConstantsAsync()
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>("""
            class C
            {
                int Next() => 0;

                bool M(string text)
                    => ({|RUL0002:Next() >= 0|} && {|RUL0002:Next() <= 10|}) || text == null || text == null;
            }
            """);

    [Theory]
    [InlineData("{|RUL0002:DayOfWeek.Monday <= day|}")]
    [InlineData("{|RUL0002:(int)l < 5|}")]
    [InlineData("{|RUL0002:x > 0|} && {|RUL0002:c < 'z'|}")]
    [InlineData("{|RUL0002:l < 5L|}")]
    [InlineData("{|RUL0002:u > 5u|}")]
    [InlineData("{|RUL0002:d < 0.5|}")]
    [InlineData("{|RUL0002:f > 0.5f|}")]
    [InlineData("{|RUL0002:i > int.MaxValue|}")]
    [InlineData("{|RUL0002:b < (byte)5|}")]
    [InlineData("{|RUL0002:m < 5m|}")]
    [InlineData("{|RUL0002:sb < sbyte.MaxValue|} || {|RUL0002:s < short.MaxValue|} || {|RUL0002:us < ushort.MaxValue|} || {|RUL0002:ul > 0|} || {|RUL0002:un > 0|}")]
    public async Task ReportsASingleComparisonWithAConstantAsync(string condition)
        => await VerifySingleAsync($$"""
            bool z = {{condition}};
            """);

    [Theory]
    [InlineData("x < y")]
    [InlineData("b < 5")]
    [InlineData("0 <= u")]
    [InlineData("x <= int.MaxValue")]
    [InlineData("""c >= '\0'""")]
    [InlineData("m <= decimal.MaxValue")]
    [InlineData("l < long.MinValue")]
    [InlineData("d > double.PositiveInfinity")]
    [InlineData("f < float.NegativeInfinity")]
    [InlineData("d < double.NaN")]
    [InlineData("f >= float.NaN")]
    [InlineData("1 < 2")]
    [InlineData("sb >= sbyte.MinValue || s >= short.MinValue || us <= ushort.MaxValue || ul >= 0 || un >= 0 || level >= Level.None")]
    public async Task DoesNotReportASingleComparisonThatIsNotEquivalentAsync(string condition)
        => await VerifySingleAsync($$"""
            bool z = {{condition}};
            """);

    [Theory]
    [InlineData("Expression<Func<int, bool>> expression = v => v < 0;")]
    [InlineData("Expression<Func<int, bool>> expression = v => v >= 0 && v <= 10;")]
    public async Task DoesNotReportAComparisonInAnExpressionTreeAsync(string statement)
        => await VerifySingleAsync(statement);

    [Fact]
    public async Task ReportsAComparisonInADelegateWhoseResultIsAnExpressionTreeAsync()
        => await VerifySingleAsync("Use(Make(v => {|RUL0002:v < 0|}));");

    private static async Task VerifyChainAsync(string condition)
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>($$"""
            #pragma warning disable CS0252

            readonly struct Wrapped
            {
                public static implicit operator Wrapped(int value) => default;

                public static implicit operator int(Wrapped wrapped) => 0;
            }

            class C
            {
                bool M(double d, float f, string s, object o, Wrapped wrapped, System.ReadOnlySpan<char> span)
                    => {{condition}};
            }
            """);

    private static async Task VerifySingleAsync(string statement)
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>($$"""
            using System;
            using System.Linq.Expressions;

            enum Level : byte { None }

            class C
            {
                static Expression<Func<int, bool>> Make(Func<int, bool> test) => value => true;

                static void Use(Expression<Func<int, bool>> expression) { }

                bool M(int x, int y, long l, byte b, char c, double d, float f, uint u, DayOfWeek day, decimal m, nint i, sbyte sb, short s, ushort us, ulong ul, nuint un, Level level)
                {
            {{statement}}

                    return true;
                }
            }
            """);
}
