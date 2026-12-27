using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ExceptionTextAnalyzerTests
{
    private static async Task RunAsync(string source)
        => await AnalyzerRunner.VerifyAsync<ExceptionTextAnalyzer>($$"""
            using System;

            public interface ICoded
            {
                int Code { get; }
            }

            public class BaseException : Exception
            {
                public int Status { get; init; }

                public override string ToString() => $"{base.ToString()} Status: {Status}";
            }

            {{source}}
            """);

    [Theory]
    [InlineData("public class {|RUL0016:SampleException|} : Exception { public int Code { get; init; } }")]
    [InlineData("internal sealed class {|RUL0016:SampleException|} : InvalidOperationException { internal int Code { get; init; } }")]
    [InlineData("public abstract class {|RUL0016:SampleException|} : Exception { protected int Code { get; init; } }")]
    [InlineData("public class {|RUL0016:SampleException|} : BaseException { public int Code { get; init; } }")]
    [InlineData("public class {|RUL0016:SampleException|} : Exception { public int Code { get; init; } public string ToString(string format) => format; }")]
    [InlineData("public class {|RUL0016:SampleException|} : Exception { public int Code { get; init; } public new string ToString() => string.Empty; }")]
    public async Task ReportsAnAddedPropertyWithoutToStringAsync(string source)
        => await RunAsync(source);

    [Theory]
    [InlineData("""public class SampleException : Exception { public int Code { get; init; } public override string ToString() => $"{base.ToString()} Code: {Code}"; }""")]
    [InlineData("public class SampleException : Exception { }")]
    [InlineData("public class SampleException : BaseException { }")]
    [InlineData("public class SampleException : Exception { public override string Message => string.Empty; }")]
    [InlineData("public class SampleException : Exception { private int Code { get; init; } public static int Count { get; set; } }")]
    [InlineData("public class SampleException : Exception, ICoded { int ICoded.Code => 1; }")]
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
