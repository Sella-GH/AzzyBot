using System.Threading.Tasks;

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

                private struct Entry { public int Value; }

                private static int Length { get; set; }

                private static int GetLength() => Length;

                private static void Fill(Span<byte> buffer) => buffer.Clear();

                {{code}}
            }
            """);

    [Theory]
    [InlineData("public static void Run() { Span<byte> buffer = {|RUL0022:stackalloc byte[1025]|}; }")]
    [InlineData("public static void Run() { Span<char> buffer = {|RUL0022:stackalloc char[Limit + 1]|}; }")]
    [InlineData("public static unsafe void Run() { long* buffer = {|RUL0022:stackalloc long[129]|}; }")]
    [InlineData("public static void Run() { Span<Entry> buffer = {|RUL0022:stackalloc Entry[2000]|}; }")]
    [InlineData("public static void Run() { Span<DayOfWeek> days = {|RUL0022:stackalloc DayOfWeek[257]|}; }")]
    [InlineData("public static void Run() { Span<byte> first = stackalloc byte[1000]; Span<byte> second = {|RUL0022:stackalloc byte[1025]|}; }")]
    public async Task ReportsMoreThan1024BytesAsync(string code)
        => await RunAsync(code);

    [Theory]
    [InlineData("byte", "200")]
    [InlineData("sbyte", "127")]
    [InlineData("short", "200")]
    [InlineData("ushort", "200")]
    [InlineData("char", "'z'")]
    public async Task ReportsAConstantLengthOfASmallTypeAsync(string type, string value)
        => await RunAsync($"private const {type} Count = {value}; public static void Run() {{ Span<decimal> buffer = {{|RUL0022:stackalloc decimal[Count]|}}; }}");

    [Fact]
    public async Task DoesNotReportASmallConstantLengthOfASmallTypeAsync()
        => await RunAsync("private const byte Count = 128; public static void Run() { Span<long> buffer = stackalloc long[Count]; }");

    [Theory]
    [InlineData("public static void Run() { Span<byte> buffer = stackalloc byte[1024]; }")]
    [InlineData("public static void Run() { Span<char> buffer = stackalloc char[Limit]; }")]
    [InlineData("public static void Run() { Span<int> buffer = stackalloc[] { 1, 2, 3 }; }")]
    [InlineData("public static void Run() { Span<byte> first = stackalloc byte[1024]; Span<byte> second = stackalloc byte[1024]; }")]
    [InlineData("public static void Run(bool text) { if (text) { Span<char> buffer = stackalloc char[Limit]; } else { Span<byte> buffer = stackalloc byte[1024]; } }")]
    public async Task DoesNotReportUpTo1024BytesAsync(string code)
        => await RunAsync(code);

    [Theory]
    [InlineData("public static void Run(int length) { Span<byte> buffer = {|RUL0022:stackalloc byte[length]|}; }")]
    [InlineData("public static void Run(string text) { Span<char> buffer = {|RUL0022:stackalloc char[text.Length]|}; }")]
    [InlineData("public static void Run() { Span<byte> buffer = {|RUL0022:stackalloc byte[GetLength()]|}; }")]
    [InlineData("public static void Run(int length) { if (length > 0) { Span<byte> buffer = {|RUL0022:stackalloc byte[length]|}; } }")]
    [InlineData("private const byte Zero = 0; public static void Run(int length) { if (length > Zero) { Span<byte> buffer = {|RUL0022:stackalloc byte[length]|}; } }")]
    [InlineData("private const short Missing = -1; public static void Run(int length) { if (length > Missing) { Span<byte> buffer = {|RUL0022:stackalloc byte[length]|}; } }")]
    [InlineData("public static void Run(int length, int other) { if (other > Limit) return; Span<byte> buffer = {|RUL0022:stackalloc byte[length]|}; }")]
    [InlineData("public static void Run(int length, int other) { if (length > other) return; Span<byte> buffer = {|RUL0022:stackalloc byte[length]|}; }")]
    [InlineData("public static void Run(int length, int other) { if (length > Limit) return; Span<byte> buffer = {|RUL0022:stackalloc byte[length + other]|}; }")]
    [InlineData("public static void Run(int length) { Span<byte> buffer = {|RUL0022:stackalloc byte[length]|}; if (length > Limit) return; }")]
    public async Task ReportsALengthWithoutALimitAsync(string code)
        => await RunAsync(code);

    [Theory]
    [InlineData("public static void Run(int length) { Span<byte> buffer = length <= 1024 ? stackalloc byte[length] : new byte[length]; }")]
    [InlineData("public static void Run(int length) { Span<byte> buffer = length is > 0 and <= Limit ? stackalloc byte[length] : new byte[length]; }")]
    [InlineData("private const byte Small = 200; public static void Run(int length) { if (length > Small) return; Span<byte> buffer = stackalloc byte[length]; }")]
    [InlineData("public static void Run(int length) { if (Limit < length) return; Span<byte> buffer = stackalloc byte[length]; }")]
    [InlineData("public static void Run(int length) { ArgumentOutOfRangeException.ThrowIfGreaterThan(length, Limit); Span<byte> buffer = stackalloc byte[length]; }")]
    [InlineData("public static void Run(int length) { Span<byte> buffer = stackalloc byte[Math.Min(length, Limit)]; }")]
    [InlineData("public static void Run(int length) { int size = int.Clamp(length, 1, Limit); Span<byte> buffer = stackalloc byte[size]; }")]
    [InlineData("public static void Run(string text) { if (text.Length > Limit) return; Span<char> buffer = stackalloc char[text.Length + 1]; }")]
    [InlineData("public static void Run(string text) { if (text.Length > Limit) return; int length = text.Length; Span<char> buffer = stackalloc char[length]; }")]
    [InlineData("public static void Run() { int length = GetLength(); if (length > Limit) return; Fill(stackalloc byte[length]); }")]
    public async Task DoesNotReportALengthWithALimitAsync(string code)
        => await RunAsync(code);
}
