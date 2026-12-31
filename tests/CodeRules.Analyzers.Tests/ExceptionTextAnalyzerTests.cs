using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ExceptionTextAnalyzerTests
{
    private static async Task RunAsync(string source)
        => await AnalyzerRunner.VerifyAsync<ExceptionTextAnalyzer>($$"""
            using System;

            public class BaseException : Exception
            {
                public int Status { get; init; }

                public override string ToString() => $"{base.ToString()} Status: {Status}";
            }

            {{source}}
            """);

    [Theory]
    [InlineData("public class {|RUL0016:SampleException|} : Exception { public int Code { get; init; } public new string ToString() => string.Empty; }")]
    [InlineData("public class {|RUL0016:SampleException|} : Exception { public int Code { get; init; } public override string Message => string.Empty; }")]
    public async Task ReportsAnAddedPropertyWithoutToStringAsync(string source)
        => await RunAsync(source);

    [Theory]
    [InlineData("public class SampleException : Exception { public override string Message => string.Empty; }")]
    [InlineData("public class SampleException : Exception { private int Code { get; init; } public static int Count { get; set; } }")]
    [InlineData("public class Sample { public Exception? Failure { get; init; } }")]
    public async Task DoesNotReportATypeThatShowsItsPropertiesOrAddsNoneAsync(string source)
        => await RunAsync(source);

    [Fact]
    public async Task DoesNotReportAPartialTypeThatShowsItsPropertiesInItsOtherPartAsync()
        => await RunAsync("""
            public partial class SampleException : Exception
            {
                public int Code { get; init; }
            }

            public partial class SampleException
            {
                public override string ToString() => $"{base.ToString()} Code: {Code}";
            }
            """);
}
