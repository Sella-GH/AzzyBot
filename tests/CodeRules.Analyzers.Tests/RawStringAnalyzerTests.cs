using System.Threading.Tasks;

using Microsoft.CodeAnalysis.CSharp;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class RawStringAnalyzerTests
{
    private static async Task RunAsync(string members)
        => await AnalyzerRunner.VerifyAsync<RawStringAnalyzer>(AnalyzerRunner.InClass($"""
            private static readonly int Id = 1;
            private static readonly TimeSpan Time = TimeSpan.Zero;

            {members}
            """));

    [Theory]
    [InlineData("""private string _text = {|RUL0024:"songs\\new"|};""")]
    [InlineData("""private string _text = {|RUL0024:@"The song ""Intro""."|};""")]
    [InlineData("private string _text = {|RUL0024:@\"first\nsecond\"|};")]
    [InlineData("""private static ReadOnlySpan<byte> Name => {|RUL0024:@"songs\intro"u8|};""")]
    public async Task ReportsALiteralThatARawStringShowsAsItIsAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("""private string Text => {|RUL0024:$"The song \"{Id}\"."|};""")]
    [InlineData("""private string Text => {|RUL0024:$"{Time:hh\\:mm}"|};""")]
    [InlineData("""private string Text => {|RUL0024:$"{Id}\\{Id}"|};""")]
    [InlineData("""private string Text => {|RUL0024:$@"songs\{Id}.mp3"|};""")]
    public async Task ReportsAnInterpolatedStringByItsOwnTextsAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("""private string _text = "It\'s here";""")]
    [InlineData("""private string _text = @"The song";""")]
    public async Task DoesNotReportATextWithoutAQuoteOrABackslashAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("""private string _text = "\"Intro\" plays";""")]
    [InlineData("""private string _text = "The song \"Intro\"";""")]
    [InlineData("""private string Text => $"\"{Id}\" plays";""")]
    [InlineData("""private string Text => $"The song \"{Id}\"";""")]
    public async Task DoesNotReportATextOnOneLineWithAQuoteAtItsEdgeAsync(string member)
        => await RunAsync(member);

    [Fact]
    public async Task ReportsAQuoteAtTheEdgeOfLinesAsync()
        => await RunAsync("private string Text => {|RUL0024:$@\"{Id}\nthe {Id}\"\"second\"\"\"|};");

    [Theory]
    [InlineData("""private string _text = "\r\"Intro\"";""")]
    [InlineData("""private string _text = "\t\\";""")]
    [InlineData("""private string _text = "\0\\";""")]
    [InlineData("""private string _text = "\u0041\\";""")]
    [InlineData("""private string _text = "\U00000041\\";""")]
    [InlineData("""private string _text = "\x41\\";""")]
    [InlineData("""private string _text = "\a\\";""")]
    [InlineData("""private string _text = "\b\\";""")]
    [InlineData("""private string _text = "\f\\";""")]
    [InlineData("""private string _text = "\v\\";""")]
    [InlineData("""private string _text = "\e\\";""")]
    [InlineData("""private string Text => $"\"{Id}\"\n";""")]
    public async Task DoesNotReportATextWithAControlEscapeAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("""""private string Text => $"""\"{Id}\" """;""""")]
    [InlineData("""""private string _text = """songs\\intro""";""""")]
    public async Task DoesNotReportARawStringLiteralAsync(string member)
        => await RunAsync(member);

    [Fact]
    public async Task DoesNotReportBeforeCSharp11Async()
        => await AnalyzerRunner.VerifyParsedAsync<RawStringAnalyzer>
        (
            AnalyzerRunner.InClass("""private string _text = "songs\\intro"; private string _other = @"songs\intro";"""),
            static options => options.WithLanguageVersion(LanguageVersion.CSharp9)
        );

    [Fact]
    public async Task ReportsFromCSharp11OnAsync()
        => await AnalyzerRunner.VerifyParsedAsync<RawStringAnalyzer>
        (
            AnalyzerRunner.InClass("""private string _text = {|RUL0024:"songs\\intro"|};"""),
            static options => options.WithLanguageVersion(LanguageVersion.CSharp11)
        );
}
