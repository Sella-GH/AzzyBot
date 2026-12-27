using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ParenthesisLayoutAnalyzerTests
{
    private const string Usings = """
        using System;
        using System.Collections.Generic;

        """;

    private static async Task RunAsync(string members)
    {
        string source = $$"""
            {{Usings}}
            [AttributeUsage(AttributeTargets.All)]
            internal sealed class MarkAttribute(string first, string second) : Attribute;

            internal delegate void Handler(int first, int second);

            internal sealed class Sample
            {
                public Sample() { }

                public Sample(int first, int second) { }

            {{members}}
            }
            """;

        await AnalyzerRunner.VerifyAsync<ParenthesisLayoutAnalyzer>(source);
    }

    [Fact]
    public async Task SingleLineListsAreNotReportedAsync()
        => await RunAsync("""
            private static int Add(int first, int second) => first + second;

            private static int Run() => Add(1, 2);

            private static Sample Create() => new Sample(1, 2);

            [Mark("a", "b")]
            private static void Marked() { }

            private static void Empty() { }
        """);

    [Fact]
    public async Task ListsWithOwnLineParenthesesAreNotReportedAsync()
        => await RunAsync("""
            private static int Add
            (
                int first,
                int second
            )
            {
                return first + second;
            }

            private static int Run()
            {
                int sum = Add
                (
                    1,
                    2
                );

                Sample sample = new Sample
                (
                    first: 1,
                    second: sum
                );

                return sample is null ? 0 : sum;
            }

            [Mark
            (
                "a",
                "b"
            )]
            private static void Marked() { }
        """);

    [Fact]
    public async Task AListWhoseItemsStartOnTheLineOfTheParenthesisIsNotReportedAsync()
        => await RunAsync("""
            private static void Run(List<int> items)
            {
                items.ForEach(item =>
                {
                    Console.WriteLine(item);
                });

                items.RemoveAll(static item => item
                    is 0);
            }
        """);

    [Theory]
    [InlineData("""
            private static int Add{|RUL0006:(|}
                int first,
                int second
            )
            {
                return first + second;
            }
        """)]
    [InlineData("""
            private Sample{|RUL0006:(|}
                int first,
                int second,
                int third
            ) { }
        """)]
    [InlineData("""
            private static void Run()
            {
                static int Add{|RUL0006:(|}
                    int first,
                    int second
                )
                {
                    return first + second;
                }

                _ = Add(1, 2);
            }
        """)]
    public async Task AnOpeningParenthesisAtTheEndOfTheNameLineOfAParameterListIsReportedAsync(string members)
        => await RunAsync(members);

    [Fact]
    public async Task AnArgumentOnTheLineOfTheParenthesisIsReportedAsync()
        => await RunAsync("""
            private static int Add(int first, int second) => first + second;

            private static int Run()
            {
                return Add{|RUL0006:(|}1,
                    2
                );
            }
        """);

    [Fact]
    public async Task AClosingParenthesisAfterTheLastItemIsReportedAsync()
        => await RunAsync("""
            private static int Add(int first, int second) => first + second;

            private static int Run()
            {
                return Add
                (
                    1,
                    2{|RUL0006:)|};
            }
        """);

    [Theory]
    [InlineData("""
            private static Sample Create()
            {
                return new Sample{|RUL0006:(|}
                    1,
                    2
                );
            }
        """)]
    [InlineData("""
            private static Sample Create()
            {
                Sample sample = new{|RUL0006:(|}
                    1,
                    2
                );

                return sample;
            }
        """)]
    public async Task AnObjectCreationIsReportedAsync(string members)
        => await RunAsync(members);

    [Fact]
    public async Task AnAttributeArgumentListIsReportedAsync()
        => await RunAsync("""
            [Mark{|RUL0006:(|}
                "a",
                "b"
            )]
            private static void Marked() { }
        """);

    [Fact]
    public async Task AParameterListOfALambdaIsNotReportedAsync()
        => await RunAsync("""
            private static void Run()
            {
                Func<int, int, int> add = (first,
                    second) => first + second;

                _ = add(1, 2);
            }
        """);

    [Fact]
    public async Task AParameterListOfAnAnonymousMethodIsNotReportedAsync()
        => await RunAsync("""
            private static void Run()
            {
                Func<int, int, int> add = delegate (int first,
                    int second)
                {
                    return first + second;
                };

                _ = add(1, 2);
            }
        """);
}
