using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class RelationalPatternAnalyzerTests
{
    [Theory]
    [InlineData("x >= 0 && x <= 10")]
    [InlineData("x > 0 && x < 10")]
    [InlineData("0 <= x && 10 >= x")]
    [InlineData("x < 0 || x > 10")]
    [InlineData("x == 1 || x == 2")]
    [InlineData("x != 1 && x != 2")]
    [InlineData("x == 1 || x == 2 || x == 3")]
    [InlineData("1 == x || 2 == x")]
    public async Task ReportsComparisonChainsOfOneValueAsync(string condition)
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>($$"""
            class C
            {
                bool M(int x)
                    => {|RUL0002:{{condition}}|};
            }
            """);

    [Theory]
    [InlineData("l == 1 || l == 2")]
    [InlineData("b >= 1 && b <= 9")]
    [InlineData("d == 1 || d == 2.5")]
    [InlineData("n == 1 || n == 2")]
    [InlineData("m == 1 || m == 2.5m")]
    [InlineData("c == 'a' || c == 'b'")]
    [InlineData("""
        s == "a" || s == "b"
        """)]
    public async Task ReportsAChainWhoseConstantsTheTypeOfTheValueTakesAsync(string condition)
        => await VerifyChainAsync($"{{|RUL0002:{condition}|}}");

    [Theory]
    [InlineData("f == 0.1 || f == 0.2")]
    [InlineData("x == 1L || x == 2L")]
    [InlineData("d == double.NaN || d == 1.0")]
    [InlineData("""
        o == "a" || o == "b"
        """)]
    [InlineData("money == 1 || money == 2")]
    [InlineData("wrapped == 1 || wrapped == 2")]
    [InlineData("wrapped >= 1 && wrapped <= 9")]
    public async Task DoesNotReportAChainThatAPatternCannotExpressAsync(string condition)
        => await VerifyChainAsync(condition);

    [Fact]
    public async Task ReportsChainWithAnUnrelatedOperandAndReportsOnlyOnceAsync()
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>("""
            class C
            {
                bool M(int x, bool y)
                    => {|RUL0002:y && x >= 0 && x <= 10 && x != 5|};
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

    [Fact]
    public async Task ReportsNestedChainsInsideParenthesesSeparatelyAsync()
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>("""
            class C
            {
                bool M(int x, int y)
                    => ({|RUL0002:x >= 0 && x <= 10|}) || ({|RUL0002:y == 1 || y == 2|});
            }
            """);

    [Theory]
    [InlineData("x == 1 && x == 2")]
    [InlineData("x != 1 || x != 2")]
    [InlineData("x == 1 || y == 2")]
    [InlineData("x >= low && x >= y")]
    [InlineData("x == low || x == 2")]
    [InlineData("x is >= 0 and <= 10")]
    public async Task DoesNotReportOtherComparisonsAsync(string condition)
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>($$"""
            class C
            {
                bool M(int x, int y, int low)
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
    [InlineData("{|RUL0002:x < 0|}")]
    [InlineData("{|RUL0002:x > 0|}")]
    [InlineData("{|RUL0002:x <= 0|}")]
    [InlineData("{|RUL0002:x >= 0|}")]
    [InlineData("{|RUL0002:0 < x|}")]
    [InlineData("{|RUL0002:0 >= x|}")]
    [InlineData("{|RUL0002:0 > x|}")]
    [InlineData("{|RUL0002:0 <= x|}")]
    [InlineData("{|RUL0002:Limit > _field|}")]
    [InlineData("{|RUL0002:DayOfWeek.Monday <= day|}")]
    [InlineData("{|RUL0002:(int)l < 5|}")]
    [InlineData("{|RUL0002:x > 0|} && {|RUL0002:c < 'z'|}")]
    [InlineData("{|RUL0002:x < -1|}")]
    [InlineData("{|RUL0002:x + 1 > 3|}")]
    [InlineData("{|RUL0002:x > Limit|}")]
    [InlineData("{|RUL0002:l < 5L|}")]
    [InlineData("{|RUL0002:l < 5|}")]
    [InlineData("{|RUL0002:u > 5u|}")]
    [InlineData("{|RUL0002:d < 0.5|}")]
    [InlineData("{|RUL0002:f > 0.5f|}")]
    [InlineData("{|RUL0002:d < double.PositiveInfinity|}")]
    [InlineData("{|RUL0002:u > 0|}")]
    [InlineData("{|RUL0002:u <= 0|}")]
    [InlineData("{|RUL0002:x < int.MaxValue|}")]
    [InlineData("{|RUL0002:x >= int.MaxValue|}")]
    [InlineData("{|RUL0002:d <= double.PositiveInfinity|}")]
    [InlineData("{|RUL0002:i > int.MaxValue|}")]
    [InlineData("{|RUL0002:c >= 'a'|}")]
    [InlineData("{|RUL0002:b < (byte)5|}")]
    [InlineData("{|RUL0002:m < 5m|}")]
    [InlineData("{|RUL0002:m < 5|}")]
    [InlineData("{|RUL0002:i < 5|}")]
    [InlineData("{|RUL0002:day > DayOfWeek.Monday|}")]
    [InlineData("{|RUL0002:x >= 0|} && n.HasValue")]
    [InlineData("{|RUL0002:x >= 0|} || {|RUL0002:y <= 10|}")]
    [InlineData("{|RUL0002:x >= 0|} || {|RUL0002:x >= 10|}")]
    [InlineData("{|RUL0002:x >= 0|} && {|RUL0002:y <= 10|}")]
    [InlineData("({|RUL0002:x > 0|})")]
    [InlineData("{|RUL0002:x > 0|} == true")]
    public async Task ReportsASingleComparisonWithAConstantAsync(string condition)
        => await VerifySingleAsync($$"""
            bool z = {{condition}};
            """);

    [Fact]
    public async Task ReportsAComparisonOfAnotherValueBesideAChainAsync()
        => await VerifySingleAsync("""
            bool z = {|RUL0002:x >= 0 && x <= 10 && {|RUL0002:y > 0|}|};
            """);

    [Theory]
    [InlineData("x < y")]
    [InlineData("x < low")]
    [InlineData("l < x")]
    [InlineData("x < 5L")]
    [InlineData("5L > x")]
    [InlineData("x < Limit * 2 + _field")]
    [InlineData("x < _field")]
    [InlineData("b < 5")]
    [InlineData("c < 65")]
    [InlineData("f < 1.5")]
    [InlineData("u < 0")]
    [InlineData("u >= 0")]
    [InlineData("0 <= u")]
    [InlineData("x <= int.MaxValue")]
    [InlineData("int.MinValue <= x")]
    [InlineData("""c >= '\0'""")]
    [InlineData("m <= decimal.MaxValue")]
    [InlineData("0 > u")]
    [InlineData("x > int.MaxValue")]
    [InlineData("int.MinValue > x")]
    [InlineData("l < long.MinValue")]
    [InlineData("""c < '\0'""")]
    [InlineData("b > byte.MaxValue")]
    [InlineData("m > decimal.MaxValue")]
    [InlineData("d > double.PositiveInfinity")]
    [InlineData("f < float.NegativeInfinity")]
    [InlineData("d < double.NaN")]
    [InlineData("double.NaN < d")]
    [InlineData("f >= float.NaN")]
    [InlineData("1 < 2")]
    [InlineData("Limit > 3")]
    [InlineData("money < 5")]
    [InlineData("money > new Money(5)")]
    [InlineData("n < 5")]
    [InlineData("x == 0")]
    [InlineData("x != 0")]
    [InlineData("x is < 0")]
    [InlineData("d < f")]
    public async Task DoesNotReportASingleComparisonThatIsNotEquivalentAsync(string condition)
        => await VerifySingleAsync($$"""
            bool z = {{condition}};
            """);

    [Theory]
    [InlineData("Expression<Func<int, bool>> expression = v => v < 0;")]
    [InlineData("Expression<Func<int, bool>> expression = v => 0 < v && v > 3;")]
    [InlineData("Expression<Func<int, Func<int, bool>>> expression = v => w => w < 0;")]
    [InlineData("Expression<Func<int, bool>> expression = v => v >= 0 && v <= 10;")]
    [InlineData("Expression<Func<int, bool>> expression = v => v < 0 || v > 10;")]
    [InlineData("Expression<Func<int, bool>> expression = v => v == 1 || v == 2;")]
    [InlineData("bool z = queryable.Where(v => v > 3).Any();")]
    [InlineData("bool z = queryable.Where(v => v >= 0 && v <= 10).Any();")]
    [InlineData("bool z = (from v in queryable where v > 3 select v).Any();")]
    public async Task DoesNotReportAComparisonInAnExpressionTreeAsync(string statement)
        => await VerifySingleAsync(statement);

    [Theory]
    [InlineData("Func<int, bool> predicate = v => {|RUL0002:v < 0|};")]
    [InlineData("bool z = new[] { 1 }.Where(v => {|RUL0002:v > 3|}).Any();")]
    [InlineData("bool z = (from v in new[] { 1 } where {|RUL0002:v > 3|} select v).Any();")]
    public async Task ReportsASingleComparisonInADelegateAsync(string statement)
        => await VerifySingleAsync(statement);

    [Theory]
    [InlineData("const int local = 3; bool z = {|RUL0002:x > local|};")]
    [InlineData("bool IsNegative(int value) => {|RUL0002:value < 0|};")]
    public async Task ReportsALocalConstantAndAnExpressionBodyAsync(string statement)
        => await VerifySingleAsync(statement);

    [Fact]
    public async Task ThePatternsOfTheReportedComparisonsCompileAsync()
        => await VerifySingleAsync("""
            bool[] results =
            [
                x is < 0, l is < 5, u is > 5u, c is >= 'a', d is < 0.5, f is > 0.5f, day is > DayOfWeek.Monday, b is < (byte)5, (int)l is < 5, x + 1 is > 3, m is < 5, i is < 5,
            ];
            """);

    private static async Task VerifyChainAsync(string condition)
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>($$"""
            #pragma warning disable CS0252, CS0660, CS0661, CS1718

            readonly struct Money
            {
                public Money(int amount) => Amount = amount;

                public int Amount { get; }

                public static bool operator ==(Money left, int right) => left.Amount == right;

                public static bool operator !=(Money left, int right) => left.Amount != right;
            }

            readonly struct Wrapped
            {
                public static implicit operator Wrapped(int value) => default;

                public static implicit operator int(Wrapped wrapped) => 0;
            }

            class C
            {
                bool M(int x, long l, byte b, char c, double d, float f, decimal m, int? n, string s, object o, Money money, Wrapped wrapped)
                    => {{condition}};
            }
            """);

    private static async Task VerifySingleAsync(string statement)
        => await AnalyzerRunner.VerifyAsync<RelationalPatternAnalyzer>($$"""
            using System;
            using System.Linq;
            using System.Linq.Expressions;

            readonly struct Money
            {
                public Money(int amount) => Amount = amount;

                public int Amount { get; }

                public static bool operator <(Money left, int right) => left.Amount < right;

                public static bool operator >(Money left, int right) => left.Amount > right;

                public static bool operator <(Money left, Money right) => left.Amount < right.Amount;

                public static bool operator >(Money left, Money right) => left.Amount > right.Amount;
            }

            class C
            {
                private const int Limit = 10;

                private int _field = 1;

                bool M(int x, int y, int low, long l, byte b, char c, double d, float f, uint u, int? n, DayOfWeek day, Money money, decimal m, nint i, IQueryable<int> queryable)
                {
            {{statement}}

                    return true;
                }
            }
            """);
}
