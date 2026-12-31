using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class CancellationCatchAnalyzerTests
{
    private static async Task RunAsync(string clause)
        => await AnalyzerRunner.VerifyAsync<CancellationCatchAnalyzer>($$"""
            using System;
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
                        Log(token);
                    }
                }

                private static void Log(object value) => GC.KeepAlive(value);
            }
            """);

    [Theory]
    [InlineData("({|RUL0014:Cancelled|})")]
    [InlineData("(Exception exception) when (exception is HttpRequestException or {|RUL0014:TaskCanceledException|})")]
    public async Task ReportsTheDerivedTypeInACatchAndItsFilterAsync(string clause)
        => await RunAsync(clause);
}
