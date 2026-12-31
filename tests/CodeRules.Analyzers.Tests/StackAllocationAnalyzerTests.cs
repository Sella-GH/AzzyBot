using System.Threading.Tasks;

using Microsoft.CodeAnalysis;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class StackAllocationAnalyzerTests
{
    private static async Task RunAsync(string code)
        => await AnalyzerRunner.VerifyUnsafeAsync<StackAllocationAnalyzer>($$"""
            using System;

            public static class Sample
            {
                private const int Limit = 512;

                private static int Length { get; set; }

                private static int GetLength() => Length;

                {{code}}
            }
            """);

    [Theory]
    [InlineData("public static void Run() { Span<char> buffer = {|RUL0022:stackalloc char[Limit + 1]|}; }")]
    [InlineData("public static unsafe void Run() { long* buffer = {|RUL0022:stackalloc long[129]|}; }")]
    [InlineData("public static void Run() { Span<DayOfWeek> days = {|RUL0022:stackalloc DayOfWeek[257]|}; }")]
    [InlineData("public static void Run() { Span<byte> first = stackalloc byte[1000]; Span<byte> second = {|RUL0022:stackalloc byte[1025]|}; }")]
    [InlineData("public static void Run() { Span<short> first = {|RUL0022:stackalloc short[513]|}; Span<ushort> second = {|RUL0022:stackalloc ushort[513]|}; }")]
    [InlineData("public static void Run() { Span<int> fits = stackalloc int[256]; Span<uint> first = {|RUL0022:stackalloc uint[257]|}; Span<float> second = {|RUL0022:stackalloc float[257]|}; }")]
    [InlineData("""
        public static void Run()
        {
            Span<ulong> first = {|RUL0022:stackalloc ulong[129]|};
            Span<double> second = {|RUL0022:stackalloc double[129]|};
            Span<nint> third = {|RUL0022:stackalloc nint[129]|};
            Span<nuint> fourth = {|RUL0022:stackalloc nuint[129]|};
            Span<DateTime> fifth = {|RUL0022:stackalloc DateTime[129]|};
        }
        """)]
    public async Task ReportsMoreThan1024BytesAsync(string code)
        => await RunAsync(code);

    [Fact]
    public async Task ReportsAConstantLengthOfASmallTypeAsync()
        => await RunAsync("private const byte Count = 200; public static void Run() { Span<decimal> buffer = {|RUL0022:stackalloc decimal[Count]|}; }");

    [Fact]
    public async Task DoesNotReportASmallConstantLengthOfASmallTypeAsync()
        => await RunAsync("private const byte Count = 128; public static void Run() { Span<long> buffer = stackalloc long[Count]; }");

    [Theory]
    [InlineData("public static void Run(bool text) { if (text) { Span<char> buffer = stackalloc char[Limit]; } else { Span<byte> buffer = stackalloc byte[1024]; } }")]
    [InlineData("public static void Run() { Span<int> buffer = stackalloc int[] { 1, 2, 3 }; }")]
    public async Task DoesNotReportUpTo1024BytesAsync(string code)
        => await RunAsync(code);

    [Theory]
    [InlineData("private const short Missing = -1; public static void Run(int length) { if (length > Missing) { Span<byte> buffer = {|RUL0022:stackalloc byte[length]|}; } }")]
    [InlineData("public static void Run(int length) { Span<byte> buffer = {|RUL0022:stackalloc byte[length]|}; if (length > Limit) return; }")]
    [InlineData("public static bool Fits(int length) => length <= Limit; public static void Run(int length) { Span<byte> buffer = {|RUL0022:stackalloc byte[length]|}; }")]
    [InlineData("public static void Run(string first, string second) { if (first.Length > Limit) return; Span<char> buffer = {|RUL0022:stackalloc char[second.Length]|}; }")]
    [InlineData("""
        public static void Run(int length, int other)
        {
            if (length == Limit || Limit < other || other < length || length is <= 0 || other is > Limit) return;

            Span<byte> buffer = {|RUL0022:stackalloc byte[length]|};
        }
        """)]
    [InlineData("""
        public static void Run(long first, uint second, ulong third)
        {
            if (first > -1 && first > 0 && second > 0 && third > 0)
            {
                Span<byte> one = {|RUL0022:stackalloc byte[(int)first]|};
                Span<byte> two = {|RUL0022:stackalloc byte[(int)second]|};
                Span<byte> three = {|RUL0022:stackalloc byte[(int)third]|};
            }
        }
        """)]
    [InlineData("""
        public static void Run(int length, int other)
        {
            ArgumentOutOfRangeException.ThrowIfLessThan(length, Limit);
            ArgumentOutOfRangeException.ThrowIfGreaterThan(other, Limit);
            ArgumentOutOfRangeException.ThrowIfGreaterThan(length, other);
            Span<byte> buffer = {|RUL0022:stackalloc byte[length]|};
        }
        """)]
    [InlineData("public static void Run(int length) { int other = Math.Min(length, Limit); int size = GetLength(); Span<byte> buffer = {|RUL0022:stackalloc byte[size]|}; }")]
    [InlineData("public static void Run(int length, int other) { Span<byte> first = {|RUL0022:stackalloc byte[Math.Max(length, Limit)]|}; Span<byte> second = {|RUL0022:stackalloc byte[Math.Min(length, other)]|}; }")]
    [InlineData("public static void Run(int[] sizes, int index) { if (index > Limit) return; Span<byte> buffer = {|RUL0022:stackalloc byte[sizes[index]]|}; }")]
    [InlineData("""
        private static int Extra;

        public static void Run(int length, sbyte small, ulong large, nint native, nuint size)
        {
            if (length > Limit) return;

            Span<byte> first = {|RUL0022:stackalloc byte[length + small]|};
            Span<byte> second = {|RUL0022:stackalloc byte[length + (int)large]|};
            Span<byte> third = {|RUL0022:stackalloc byte[length + (int)native]|};
            Span<byte> fourth = {|RUL0022:stackalloc byte[length + (int)size]|};
            Span<byte> fifth = {|RUL0022:stackalloc byte[length + Extra]|};
        }
        """)]
    [InlineData("""
        private static int GetLength(int start) => start + Length;

        public static void Run(int length, int other)
        {
            if (length > Limit || GetLength() > Limit) return;

            Span<byte> first = {|RUL0022:stackalloc byte[Math.Min(other, Limit) + GetLength()]|};
            Span<byte> second = {|RUL0022:stackalloc byte[length + GetLength(Limit)]|};
        }
        """)]
    [InlineData("""
        private static int GetLength(int start) => start + Length;

        public static void Run(int length, int other, string text)
        {
            if (length > Limit) return;

            Span<byte> first = {|RUL0022:stackalloc byte[length > 3 ? other : 1]|};
            Span<byte> second = {|RUL0022:stackalloc byte[length + (text.IndexOf('x') >= 0 ? 1 : GetLength())]|};
            Span<byte> third = {|RUL0022:stackalloc byte[length switch { > 3 => 1, _ => other }]|};
            Span<byte> fourth = {|RUL0022:stackalloc byte[length + GetLength(length > 3 ? 1 : 0)]|};
        }
        """)]
    [InlineData("""
        public static void Run(int length, double ratio)
        {
            Span<byte> first = {|RUL0022:stackalloc byte[length > 3 ? (int)ratio : 1]|};
            Span<byte> second = {|RUL0022:stackalloc byte[(length > 3 ? 1 : 0) + (int)ratio]|};
            Span<byte> third = {|RUL0022:stackalloc byte[length switch { > 3 => (int)ratio, _ => 1 }]|};
        }
        """)]
    [InlineData("""
        public static void Run(int length)
        {
            int size = 1;
            if (length > 3) size = length;

            Span<byte> buffer = {|RUL0022:stackalloc byte[size]|};
        }
        """)]
    public async Task ReportsALengthWithoutALimitAsync(string code)
        => await RunAsync(code);

    [Theory]
    [InlineData("public static void Run(int length) { Span<byte> buffer = length <= 1024 ? stackalloc byte[length] : new byte[length]; }")]
    [InlineData("public static void Run(int length) { Span<byte> buffer = length is > 0 and <= Limit ? stackalloc byte[length] : new byte[length]; }")]
    [InlineData("public static void Run(int length) { if (Limit < length) return; Span<byte> buffer = stackalloc byte[length]; }")]
    [InlineData("public static void Run(int length) { ArgumentOutOfRangeException.ThrowIfGreaterThan(length, Limit); Span<byte> buffer = stackalloc byte[length]; }")]
    [InlineData("public static void Run(int length) { int size = int.Clamp(length, 1, Limit); Span<byte> buffer = stackalloc byte[size]; }")]
    [InlineData("public static void Run(int first, int second) { if (first >= Limit || second is > Limit) return; Span<byte> one = stackalloc byte[first]; Span<byte> two = stackalloc byte[second]; }")]
    [InlineData("public static void Run(int length) { ArgumentOutOfRangeException.ThrowIfGreaterThanOrEqual(length, Limit, nameof(length)); Span<byte> buffer = stackalloc byte[length]; }")]
    [InlineData("public static void Run(int length) { Span<byte> buffer = stackalloc byte[Math.Min(length, Limit) + 1]; }")]
    [InlineData("public static void Run(int[] sizes) { if (sizes[0] > Limit) return; Span<byte> buffer = stackalloc byte[sizes[0]]; }")]
    [InlineData("""
        public static void Run(int length, int other, bool wide, string text)
        {
            if (length > 1000) return;

            Span<byte> buffer = stackalloc byte[(length + Limit + Math.Min(other, 16)) * (wide || string.IsNullOrEmpty(text) ? 2 : 1)];
        }
        """)]
    [InlineData("public static void Run(int length) { if (length > Limit) return; Span<byte> buffer = stackalloc byte[Math.Max(length, 16)]; }")]
    [InlineData("""
        public static void Run(int length, int other, string text)
        {
            Span<byte> first = stackalloc byte[Math.Min(length, 512) + (text.IndexOf('x') >= 0 ? 1 : 0)];
            Span<byte> second = stackalloc byte[Math.Min(length, 512) + (other > 3 ? 1 : 0)];
            Span<byte> third = stackalloc byte[Math.Min(length, 512) + (text.IndexOf('x') switch { < 0 => 0, _ when other > 3 => 1, _ => 2 })];
            Span<byte> fourth = stackalloc byte[length > 3 ? 2 : 1];
            Span<byte> fifth = stackalloc byte[(text.IndexOf('x') >= 0 ? 2 : 1) * 4];
        }
        """)]
    [InlineData("""
        public static void Run(int length, string text)
        {
            Span<byte> first = stackalloc byte[length switch { 1 => 4, 2 => 8, _ => throw new ArgumentOutOfRangeException(nameof(length)) }];
            Span<byte> second = stackalloc byte[length == 1 ? 4 : throw new ArgumentOutOfRangeException(nameof(length), length, null)];
            Span<byte> third = stackalloc byte[text switch { { Length: 3 } => 1, _ => 2 }];
        }
        """)]
    public async Task DoesNotReportALengthWithALimitAsync(string code)
        => await RunAsync(code);

    [Fact]
    public async Task DoesNotReportALengthComparedInAnEarlierTopLevelStatementAsync()
        => await AnalyzerRunner.VerifyAsync<StackAllocationAnalyzer>
        (
            """
            using System;

            if (args.Length > 100)
                return;

            Span<byte> buffer = stackalloc byte[args.Length];
            """,
            outputKind: OutputKind.ConsoleApplication
        );
}
