using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class AsyncVoidNameAnalyzerTests
{
    private static async Task RunAsync(string code)
        => await AnalyzerRunner.VerifyAsync<AsyncVoidNameAnalyzer>($$"""
            using System;
            using System.Threading.Tasks;

            public class Base
            {
                protected virtual void OpenAsync() { }
            }

            public sealed class Sample : Base
            {
                {{code}}
            }
            """);

    [Theory]
    [InlineData("private async void {|RUL0020:OnLoadedAsync|}(object sender, EventArgs args) => await Task.Delay(1);")]
    [InlineData("public static async void {|RUL0020:RunAsync|}() { await Task.Delay(1); }")]
    [InlineData("private void Run() { Start(); async void {|RUL0020:StartAsync|}() => await Task.Delay(1); void Start() => StartAsync(); }")]
    public async Task ReportsTheSuffixAsync(string code)
        => await RunAsync(code);

    [Theory]
    [InlineData("private async void OnLoaded(object sender, EventArgs args) => await Task.Delay(1);")]
    [InlineData("private async Task RunAsync() => await Task.Delay(1);")]
    [InlineData("private void RunAsync() { }")]
    [InlineData("protected override async void OpenAsync() => await Task.Delay(1);")]
    [InlineData("private async void Async1() => await Task.Delay(1);")]
    public async Task DoesNotReportAnotherNameOrADictatedOneAsync(string code)
        => await RunAsync(code);

    [Fact]
    public async Task DoesNotReportTheImplementationOfAnInterfaceAsync()
        => await AnalyzerRunner.VerifyAsync<AsyncVoidNameAnalyzer>("""
            using System.Threading.Tasks;

            public interface IHandler
            {
                void LoadAsync();
            }

            public sealed class Implicit : IHandler
            {
                public async void LoadAsync() => await Task.Delay(1);
            }

            public sealed class Explicit : IHandler
            {
                async void IHandler.LoadAsync() => await Task.Delay(1);
            }
            """);
}
