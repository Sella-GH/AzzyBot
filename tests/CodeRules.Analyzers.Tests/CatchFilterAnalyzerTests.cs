using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class CatchFilterAnalyzerTests
{
    private static async Task RunAsync(string clause, string body = "Log(exception);")
        => await AnalyzerRunner.VerifyAsync<CatchFilterAnalyzer>($$"""
            using System;
            using System.IO;
            using System.Net.Http;
            using System.Threading;
            using System.Threading.Tasks;
            using Cancelled = System.Threading.Tasks.TaskCanceledException;

            public static class Sample
            {
                public static void Run(CancellationToken token)
                {
                    try
                    {
                        GC.Collect();
                    }
                    catch {{clause}}
                    {
                        {{body}}
                    }
                }

                private static bool IsExpected(Exception exception) => exception is IOException;

                private static void Log(object value) => GC.KeepAlive(value);
            }
            """);

    [Theory]
    [InlineData("(Exception exception) when ({|RUL0013:exception is not OperationCanceledException|})")]
    [InlineData("(Exception exception) when ({|RUL0013:exception is not (IOException or OperationCanceledException)|})")]
    [InlineData("(Exception exception) when ({|RUL0013:exception is not IOException and not OperationCanceledException|})")]
    [InlineData("(Exception exception) when ({|RUL0013:exception is not IOException && exception is not OperationCanceledException|})")]
    [InlineData("(Exception exception) when ({|RUL0013:!(exception is IOException)|})")]
    [InlineData("(Exception exception) when ({|RUL0013:!(exception is IOException || exception is OperationCanceledException)|})")]
    [InlineData("(Exception exception) when ({|RUL0013:!(exception is IOException or OperationCanceledException)|})")]
    [InlineData("(SystemException exception) when ({|RUL0013:exception is not IOException|})")]
    public async Task ReportsAFilterThatOnlyLeavesTypesOutAsync(string clause)
        => await RunAsync(clause);

    [Theory]
    [InlineData("(Exception exception)")]
    [InlineData("(IOException exception) when (exception is not FileNotFoundException)")]
    [InlineData("(Exception exception) when (exception is IOException or UnauthorizedAccessException)")]
    [InlineData("(Exception exception) when (exception is not null)")]
    [InlineData("(Exception exception) when (!token.IsCancellationRequested)")]
    [InlineData("(Exception exception) when (exception is not OperationCanceledException && !token.IsCancellationRequested)")]
    [InlineData("(Exception exception) when (IsExpected(exception))")]
    [InlineData("(Exception exception) when (!IsExpected(exception))")]
    public async Task DoesNotReportACatchThatNamesItsTypesOrAsksSomethingElseAsync(string clause)
        => await RunAsync(clause);

    [Theory]
    [InlineData("throw;")]
    [InlineData("Log(exception); throw;")]
    [InlineData("""throw new InvalidOperationException("The run failed.", exception);""")]
    public async Task DoesNotReportACatchThatThrowsAsync(string body)
        => await RunAsync("(Exception exception) when (exception is not OperationCanceledException)", body);

    [Fact]
    public async Task ReportsACatchWhoseLambdaThrowsAsync()
        => await RunAsync("(Exception exception) when ({|RUL0013:exception is not OperationCanceledException|})", "Action rethrow = () => throw exception; Log(rethrow);");
}
