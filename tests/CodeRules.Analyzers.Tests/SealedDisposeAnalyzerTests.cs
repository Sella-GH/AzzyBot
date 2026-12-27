using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class SealedDisposeAnalyzerTests
{
    private static async Task RunAsync(string source)
        => await AnalyzerRunner.VerifyAsync<SealedDisposeAnalyzer>($$"""
            using System;

            public interface ISwitch
            {
                void Dispose(bool disposing);
            }

            public class Base : IDisposable
            {
                public void Dispose()
                {
                    Dispose(true);
                    GC.SuppressFinalize(this);
                }

                protected virtual void Dispose(bool disposing) { }
            }

            public class Owner
            {
                ~Owner() { }
            }

            {{source}}
            """);

    [Theory]
    [InlineData("public sealed class Log : IDisposable { public void Dispose() => Dispose(true); private void {|RUL0015:Dispose|}(bool disposing) { } }")]
    [InlineData("public sealed class Log : IDisposable { public void Dispose() { {|RUL0015:GC.SuppressFinalize(this)|}; } }")]
    [InlineData("public sealed class Log : IDisposable { public void Dispose() => {|RUL0015:GC.SuppressFinalize(this)|}; }")]
    [InlineData("public sealed record class Log : IDisposable { public void Dispose() => {|RUL0015:GC.SuppressFinalize(this)|}; }")]
    [InlineData("public sealed class Log : IDisposable { public void Dispose() => {|RUL0015:GC.SuppressFinalize((object)this)|}; }")]
    public async Task ReportsThePatternInASealedClassAsync(string source)
        => await RunAsync(source);

    [Theory]
    [InlineData("public sealed class Log : IDisposable { public void Dispose() { } }")]
    [InlineData("public sealed class Log : Base { protected override void Dispose(bool disposing) => base.Dispose(disposing); }")]
    [InlineData("public class Log : IDisposable { public void Dispose() { Dispose(true); GC.SuppressFinalize(this); } protected virtual void Dispose(bool disposing) { } }")]
    [InlineData("public sealed class Log : IDisposable { public void Dispose() => GC.SuppressFinalize(this); ~Log() { } }")]
    [InlineData("public sealed class Log : Owner, IDisposable { public void Dispose() => GC.SuppressFinalize(this); }")]
    [InlineData("public sealed class Log(Owner owner) : IDisposable { public void Dispose() => GC.SuppressFinalize(owner); }")]
    [InlineData("public sealed class Log : ISwitch { public void Dispose(bool disposing) { } }")]
    [InlineData("public sealed class Log { public void Dispose(string reason) { } public static void Dispose(bool all) { } }")]
    [InlineData("public readonly struct Log : IDisposable { public void Dispose() => Dispose(true); private void Dispose(bool disposing) { } }")]
    public async Task DoesNotReportAPlainDisposeOrAClassThatNeedsThePatternAsync(string source)
        => await RunAsync(source);
}
