using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class CompletionSourceAnalyzerTests
{
    private static async Task RunAsync(string code)
        => await AnalyzerRunner.VerifyAsync<CompletionSourceAnalyzer>($$"""
            using System.Threading.Tasks;

            public static class Sample
            {
                private const TaskCreationOptions Named = TaskCreationOptions.RunContinuationsAsynchronously;

                {{code}}
            }
            """);

    [Theory]
    [InlineData("public static object Create() => {|RUL0019:new TaskCompletionSource()|};")]
    [InlineData("public static object Create() => {|RUL0019:new TaskCompletionSource<int>()|};")]
    [InlineData("public static TaskCompletionSource<int> Create() => {|RUL0019:new()|};")]
    [InlineData("public static object Create(object state) => {|RUL0019:new TaskCompletionSource(state)|};")]
    [InlineData("public static object Create() => {|RUL0019:new TaskCompletionSource(TaskCreationOptions.None)|};")]
    [InlineData("public static object Create(object state) => {|RUL0019:new TaskCompletionSource<int>(state, TaskCreationOptions.AttachedToParent)|};")]
    public async Task ReportsASourceWithoutTheOptionAsync(string code)
        => await RunAsync(code);

    [Theory]
    [InlineData("public static object Create() => new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);")]
    [InlineData("public static object Create() => new TaskCompletionSource<int>(Named);")]
    [InlineData("public static object Create(object state) => new TaskCompletionSource<int>(state, TaskCreationOptions.AttachedToParent | TaskCreationOptions.RunContinuationsAsynchronously);")]
    [InlineData("public static object Create(TaskCreationOptions options) => new TaskCompletionSource<int>(options);")]
    [InlineData("public static object Create() => new Task(static () => { });")]
    public async Task DoesNotReportASourceWithTheOptionOrAnUnknownOneAsync(string code)
        => await RunAsync(code);
}
