using System.Threading.Tasks;

using Microsoft.CodeAnalysis;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class CommentFormAnalyzerTests
{
    private static async Task RunAsync(string members)
        => await AnalyzerRunner.VerifyAsync<CommentFormAnalyzer>(AnalyzerRunner.InClass(members));

    [Theory]
    [InlineData("private int _count; {|RUL0023:// the number of songs|}")]
    [InlineData("{|RUL0023:/*** The songs ***/|}")]
    public async Task ReportsOnlyThePlaceOfACommentBehindCodeOrInABlockAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("{|RUL0023:// done.|}")]
    [InlineData("{|RUL0023:// a song has a title.|}")]
    [InlineData("{|RUL0023:// private to this class.|}\nprivate int _count;")]
    [InlineData("{|RUL0023:// count of the songs.|}\nprivate int Count;")]
    public async Task ReportsACommentThatBeginsInLowerCaseAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("{|RUL0023:// https://example.org is the site|}")]
    [InlineData("{|RUL0023:// See https://example.org for the songs|}")]
    [InlineData("{|RUL0023:// Songs|}")]
    [InlineData("{|RUL0023:// Neither ReSharper nor /// nor /** is meant here|}")]
    public async Task ReportsACommentWithAnOpenEndAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("{|RUL0023:// the first line|}\n// of one comment\n{|RUL0023:// with an open end|}")]
    [InlineData("{|RUL0023:// No full stop|}\n\n// Another comment.")]
    [InlineData("{|RUL0023:// No full stop|}\n//")]
    [InlineData("//\n{|RUL0023:// lower case.|}")]
    [InlineData("private int _count; {|RUL0023:// Behind code.|}\n{|RUL0023:// on its own.|}")]
    [InlineData("// The first comment.\n{|RUL0023:/* The second comment. */|}")]
    public async Task ReportsEachCommentOnceAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("// The songs are all here!")]
    [InlineData("// Which songs are here?")]
    [InlineData("// The songs are these:")]
    [InlineData("// The number of songs (all of them.)")]
    [InlineData("""// The song says "stop." """)]
    [InlineData("// See https://example.org/songs")]
    [InlineData("// The list of the songs (http://example.org/songs)")]
    [InlineData("// The songs end with [the one called 'stop.']")]
    [InlineData("// The page says “the button reads ‘stop.’”")]
    [InlineData("// The songs are all here.\n//")]
    public async Task DoesNotReportASentenceOfItsOwnLineAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("// songCount starts at zero.")]
    [InlineData("// net10 is the oldest target.")]
    [InlineData("// snake_case stays as it is.")]
    [InlineData("private int count;\n// count, not the total, starts at zero.")]
    [InlineData("private int count;\n// count: the number of songs.")]
    [InlineData("// max(first, second) decides the order.")]
    [InlineData("// items[row, column] holds the song.")]
    [InlineData("// dictionary<string, int> is enough here.")]
    public async Task DoesNotReportALowerCaseIdentifierAtTheStartAsync(string members)
        => await RunAsync(members);

    [Fact]
    public async Task DoesNotReportACommentWithoutALetterAsync()
        => await RunAsync("// ------------");

    [Theory]
    [InlineData("/* lang=regex */")]
    [InlineData("// ReSharper disable once UnusedMember.Local")]
    [InlineData("private int _count; // NOSONAR")]
    [InlineData("// cspell:disable-next-line")]
    [InlineData("// @formatter:off")]
    [InlineData("// csharpier-ignore")]
    [InlineData("// spell-checker:ignore abc")]
    [InlineData("/*lang=regex*/")]
    [InlineData("// Language=Regex")]
    public async Task DoesNotReportACommentThatAToolReadsAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("// private void run()\n// {\n//     count++;\n// }")]
    [InlineData("// private void run() {")]
    [InlineData("/*_count++;*/")]
    public async Task DoesNotReportCommentedOutCodeAsync(string members)
        => await RunAsync(members);

    [Fact]
    public async Task DoesNotReportADocumentationCommentThatTheParserReadsAsAPlainOneAsync()
        => await AnalyzerRunner.VerifyParsedAsync<CommentFormAnalyzer>
        (
            AnalyzerRunner.InClass("/// <summary>the count</summary>\nprivate int _count;\n/** the total */\nprivate int _total;\n{|RUL0023://// A plain comment|}"),
            static options => options.WithDocumentationMode(DocumentationMode.None)
        );

    [Fact]
    public async Task ReportsInATestProjectAsync()
        => await AnalyzerRunner.VerifyAsync<CommentFormAnalyzer>(AnalyzerRunner.InClass("{|RUL0023:// No full stop|}"), isTestProject: true);
}
