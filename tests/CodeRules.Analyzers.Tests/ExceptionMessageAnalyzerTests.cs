using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ExceptionMessageAnalyzerTests
{
    private static async Task RunAsync(string members, bool isTestProject = false)
    {
        string source = $$"""
            using System;

            public static class Sample
            {
                private const string Text = "Without a full stop";
                private const string Sentence = "With a full stop.";

                {{members}}
            }
            """;

        await AnalyzerRunner.VerifyAsync<ExceptionMessageAnalyzer>(source, isTestProject);
    }

    [Theory]
    [InlineData("""public static void Run() => throw new InvalidOperationException({|RUL0017:"The song is missing"|});""")]
    [InlineData("""public static Exception Get() => new InvalidOperationException({|RUL0017:"The song is missing"|});""")]
    [InlineData("""public static Exception Get(Exception inner) => new InvalidOperationException({|RUL0017:"The song is missing"|}, inner);""")]
    [InlineData("""public static Exception Get(string name) => new ArgumentException({|RUL0017:"The name is empty"|}, nameof(name));""")]
    [InlineData("""public static Exception Get(string name) => new ArgumentException(paramName: nameof(name), message: {|RUL0017:"The name is empty"|});""")]
    [InlineData("""public static Exception Get(int id) => new InvalidOperationException({|RUL0017:$"The song {id} is missing"|});""")]
    [InlineData("""public static Exception Get(int id) => new InvalidOperationException({|RUL0017:"The song " + id + " is missing"|});""")]
    [InlineData("""public static Exception Get() => new InvalidOperationException({|RUL0017:"The song is missing. "|});""")]
    [InlineData("""public static Exception Get(int id) => new InvalidOperationException({|RUL0017:$"There is no song {id}"|});""")]
    [InlineData("""public static Exception Get(int id) => new InvalidOperationException({|RUL0017:"There is no song " + id|});""")]
    [InlineData("""public static Exception Get(int id) => new InvalidOperationException({|RUL0017:"There is " + $"no song {id}"|});""")]
    [InlineData("""public static Exception Get(int id) => new InvalidOperationException({|RUL0017:$"{id}: {Text}"|});""")]
    public async Task ReportsAMessageThatDoesNotEndLikeASentenceAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("""public static Exception Get() => new InvalidOperationException("The song is missing.");""")]
    [InlineData("""public static Exception Get(int id) => new InvalidOperationException($"The song {id} is missing.");""")]
    [InlineData("""public static Exception Get(int id) => new InvalidOperationException("The song " + id + " is missing.");""")]
    [InlineData("""public static Exception Get() => new InvalidOperationException("Is the server running?");""")]
    [InlineData("""public static Exception Get(Exception inner) => new InvalidOperationException($"The song is missing: {inner.Message}");""")]
    [InlineData("""public static Exception Get(Exception inner) => new InvalidOperationException("The song is missing: " + inner.Message);""")]
    [InlineData("""public static Exception Get(int id) => new InvalidOperationException($"{id}: {Sentence}");""")]
    [InlineData("public static Exception Get() => new InvalidOperationException(Text);")]
    [InlineData("public static Exception Get(string text) => new InvalidOperationException(text);")]
    [InlineData("public static Exception Get() => new InvalidOperationException();")]
    [InlineData("""public static Exception Get() => new InvalidOperationException("");""")]
    [InlineData("""public static Exception Get() => new ArgumentNullException("name");""")]
    [InlineData("""public static object Get() => new Version("1.0");""")]
    public async Task DoesNotReportASentenceOrATextThatItCannotReadAsync(string member)
        => await RunAsync(member);

    [Fact]
    public async Task ReportsAMessageInACallOfABaseConstructorAsync()
        => await AnalyzerRunner.VerifyAsync<ExceptionMessageAnalyzer>("""
            using System;

            public class FirstException : Exception
            {
                public FirstException() : base({|RUL0017:"The song is missing"|})
                {
                }
            }

            public class SecondException() : Exception({|RUL0017:"The song is missing"|});
            """);

    [Fact]
    public async Task DoesNotReportInATestProjectAsync()
        => await RunAsync("""public static Exception Get() => new InvalidOperationException("The song is missing");""", isTestProject: true);
}
