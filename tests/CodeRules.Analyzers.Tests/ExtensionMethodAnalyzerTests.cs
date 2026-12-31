using System.Threading.Tasks;

using Microsoft.CodeAnalysis.CSharp;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ExtensionMethodAnalyzerTests
{
    [Fact]
    public async Task ReportsAMethodWithAThisParameterOnceAsync()
        => await AnalyzerRunner.VerifyAsync<ExtensionMethodAnalyzer>("""
            public static partial class Extensions
            {
                public static int {|RUL0029:Double|}(this int value) => value * 2;

                internal static partial int {|RUL0029:Half|}(this int value);

                internal static partial int Half(this int value) => value / 2;
            }
            """);

    [Fact]
    public async Task DoesNotReportABlockAnOrdinaryMethodOrALoggerMessageAsync()
        => await AnalyzerRunner.VerifyAsync<ExtensionMethodAnalyzer>("""
            using System;

            namespace Microsoft.Extensions.Logging
            {
                public interface ILogger;

                [AttributeUsage(AttributeTargets.Method)]
                public sealed class LoggerMessageAttribute : Attribute;
            }

            namespace Sample
            {
                using Microsoft.Extensions.Logging;

                public static partial class Extensions
                {
                    extension(int value)
                    {
                        public int Double() => value * 2;
                    }

                    public static int Triple(int value) => value * 3;

                    [LoggerMessage]
                    public static partial void LogStart(this ILogger logger);

                    public static partial void LogStart(this ILogger logger) { }
                }
            }
            """);

    [Fact]
    public async Task DoesNotReportALanguageVersionWithoutTheBlockAsync()
        => await AnalyzerRunner.VerifyParsedAsync<ExtensionMethodAnalyzer>
        (
            """
            public static class Extensions
            {
                public static int Double(this int value) => value * 2;
            }
            """,
            static options => options.WithLanguageVersion(LanguageVersion.CSharp13)
        );
}
