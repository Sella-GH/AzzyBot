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

            private static string Get(string text) => text;

            {members}
            """));

    [Theory]
    [InlineData("""private string _text = {|RUL0024:"The song \"Intro\"."|};""")]
    [InlineData("""private string _text = {|RUL0024:"songs\\intro"|};""")]
    [InlineData("""private string _text = {|RUL0024:"songs\\new"|};""")]
    [InlineData("""private string _text = {|RUL0024:"It\'s \"here\"."|};""")]
    [InlineData("""private static ReadOnlySpan<byte> Name => {|RUL0024:"songs\\intro"u8|};""")]
    [InlineData("""private string _text = {|RUL0024:@"songs\intro"|};""")]
    [InlineData("""private string _text = {|RUL0024:@"The song ""Intro""."|};""")]
    [InlineData("private string _text = {|RUL0024:@\"first\nsecond\"|};")]
    [InlineData("""private static ReadOnlySpan<byte> Name => {|RUL0024:@"songs\intro"u8|};""")]
    public async Task ReportsALiteralThatARawStringShowsAsItIsAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("""private string Text => {|RUL0024:$"The song \"{Id}\"."|};""")]
    [InlineData("""private string Text => {|RUL0024:$"songs\\{Id}"|};""")]
    [InlineData("""private string Text => {|RUL0024:$"{Time:hh\\:mm}"|};""")]
    [InlineData("""private string Text => {|RUL0024:$@"songs\{Id}"|};""")]
    [InlineData("""private string Text => {|RUL0024:@$"The song ""{Id}""."|};""")]
    [InlineData("private string Text => {|RUL0024:$@\"{Id}\nsecond\"|};")]
    [InlineData("""private string Text => $"{Get({|RUL0024:"songs\\intro"|})}";""")]
    [InlineData("""private string Text => {|RUL0024:$"A \"{Get({|RUL0024:@"songs\intro"|})}\"."|};""")]
    public async Task ReportsAnInterpolatedStringByItsOwnTextsAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("""private string _text = "The song";""")]
    [InlineData("""private string _text = "It\'s here";""")]
    [InlineData("""private char _quote = '\"';""")]
    [InlineData("""private char _separator = '\\';""")]
    [InlineData("""private string _text = @"The song";""")]
    [InlineData("""private string Text => $@"{Id} songs";""")]
    [InlineData("""private string Text => $"{Get("intro")} songs";""")]
    [InlineData("""private string Text => $@"{Get("intro")} songs";""")]
    public async Task DoesNotReportATextWithoutAQuoteOrABackslashAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("""private string _text = "\"Intro\" plays";""")]
    [InlineData("""private string _text = "The song \"Intro\"";""")]
    [InlineData("""private string _text = "\"";""")]
    [InlineData("""private static ReadOnlySpan<byte> Name => "\"Intro\""u8;""")]
    [InlineData(""""private string _text = @"The path ""songs\intro""";"""")]
    [InlineData("""private string Text => $"\"{Id}\" plays";""")]
    [InlineData("""private string Text => $"The song \"{Id}\"";""")]
    public async Task DoesNotReportATextOnOneLineWithAQuoteAtItsEdgeAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("private string _text = {|RUL0024:@\"\"\"first\"\"\nsecond\"|};")]
    [InlineData("private string Text => {|RUL0024:$@\"{Id}\nthe \"\"second\"\"\"|};")]
    [InlineData("""private string Text => {|RUL0024:$"{Id} \"plays\" {Id}"|};""")]
    public async Task ReportsAQuoteAtTheEdgeOfLinesOrBesideAValueAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("""private string _text = "songs\\intro\n";""")]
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
    [InlineData("""private string Text => $"\"{Id}\n{Id}\"";""")]
    public async Task DoesNotReportATextWithAControlEscapeAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData("""""private string _text = """The song "Intro" in songs\intro.""";""""")]
    [InlineData("""""private string Text => $"""The song "{Id}" in songs\intro.""";""""")]
    [InlineData("""""private string Text => $"""\"{Id}\" """;""""")]
    public async Task DoesNotReportARawStringLiteralAsync(string member)
        => await RunAsync(member);

    [Theory]
    [InlineData(LanguageVersion.CSharp9)]
    [InlineData(LanguageVersion.CSharp10)]
    public async Task DoesNotReportBeforeCSharp11Async(LanguageVersion version)
        => await AnalyzerRunner.VerifyParsedAsync<RawStringAnalyzer>
        (
            AnalyzerRunner.InClass("""private string _text = "songs\\intro"; private string _other = @"songs\intro";"""),
            options => options.WithLanguageVersion(version)
        );

    [Fact]
    public async Task ReportsFromCSharp11OnAsync()
        => await AnalyzerRunner.VerifyParsedAsync<RawStringAnalyzer>
        (
            AnalyzerRunner.InClass("""private string _text = {|RUL0024:"songs\\intro"|};"""),
            static options => options.WithLanguageVersion(LanguageVersion.CSharp11)
        );
}
