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

                {{members}}
            }
            """;

        await AnalyzerRunner.VerifyAsync<ExceptionMessageAnalyzer>(source, isTestProject);
    }

    [Theory]
    [InlineData("""public static Exception Get(int id) => new InvalidOperationException({|RUL0017:"There is no song " + id|});""")]
    [InlineData("""public static Exception Get(int id) => new InvalidOperationException({|RUL0017:$"{id}: {Text}"|});""")]
    [InlineData("""public static Exception Get(int id) => new InvalidOperationException({|RUL0017:$"The song is missing (id {id})"|});""")]
    [InlineData("""public static Exception Get(Exception inner) => new InvalidOperationException({|RUL0017:$"The song is missing in {inner.Source}"|});""")]
    [InlineData("""public static Exception Get(string folder) => new InvalidOperationException({|RUL0017:$"There is no song in {folder + "/music"}"|});""")]
    [InlineData("""public static Exception Get(int total, int done) => new InvalidOperationException({|RUL0017:$"Files left: {total - done}"|});""")]
    public async Task ReportsAMessageThatDoesNotEndLikeASentenceAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("""public static Exception Get(int id) => new InvalidOperationException("The song " + id + " is missing.");""")]
    [InlineData("""public static Exception Get() => new InvalidOperationException("Is the server running?");""")]
    [InlineData("""public static Exception Get(Exception inner) => new InvalidOperationException($"The song is missing: {inner.Message}");""")]
    [InlineData("public static Exception Get() => new InvalidOperationException(Text);")]
    [InlineData("""public static Exception Get() => new InvalidOperationException("");""")]
    [InlineData("""public static Exception Get() => new ArgumentNullException("name");""")]
    [InlineData("""public static Exception Get() => new InvalidOperationException("Do not call this twice!");""")]
    [InlineData("""public static Exception Get(int id) => new InvalidOperationException("The song is missing. " + ("Its id is " + $"{id}."));""")]
    [InlineData("""public static Exception Get() => new SongException(); public sealed class SongException(string message = "The song is missing") : Exception(message);""")]
    public async Task DoesNotReportASentenceOrATextThatItCannotReadAsync(string member)
        => await RunAsync(member);

    [Fact]
    public async Task DoesNotReportATextThatIsNoMessageOfAnExceptionAsync()
        => await RunAsync("""
            public class Report
            {
                public Report(string message)
                {
                }
            }

            public sealed class SongReport : Report
            {
                public SongReport() : base("The song is missing")
                {
                }
            }

            public sealed class SongException : Exception
            {
                public static void Log(string message)
                {
                }
            }

            public static void Run()
            {
                Report report = new("The song is missing");
                SongException.Log("The song is missing");
            }
            """);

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
