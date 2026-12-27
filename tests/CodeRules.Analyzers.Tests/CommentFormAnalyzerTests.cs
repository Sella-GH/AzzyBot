using System.Threading.Tasks;

using Microsoft.CodeAnalysis;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class CommentFormAnalyzerTests
{
    private static async Task RunAsync(string members)
        => await AnalyzerRunner.VerifyAsync<CommentFormAnalyzer>(AnalyzerRunner.InClass(members));

    [Theory]
    [InlineData("private int _count; {|RUL0023:// The number of songs.|}")]
    [InlineData("private int _count; {|RUL0023:// the number of songs|}")]
    [InlineData("{|RUL0023:/* The number of songs. */|} private int _count;")]
    [InlineData("{|RUL0023:/* the number of songs */|}")]
    [InlineData("private void Run(bool all) => Run({|RUL0023:/* all */|} true);")]
    [InlineData("{|RUL0023:/*\n * The number of songs.\n */|}")]
    public async Task ReportsOnlyThePlaceOfACommentBehindCodeOrInABlockAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("{|RUL0023:// the number of songs.|}")]
    [InlineData("{|RUL0023:// done.|}")]
    [InlineData("{|RUL0023:// if the song is missing.|}")]
    [InlineData("{|RUL0023:// return early.|}")]
    [InlineData("{|RUL0023:// songs, not albums.|}")]
    public async Task ReportsACommentThatBeginsInLowerCaseAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("{|RUL0023:// The number of songs|}")]
    [InlineData("{|RUL0023:// The number of songs,|}")]
    [InlineData("{|RUL0023:// The number of songs (all of them)|}")]
    [InlineData("""{|RUL0023:// The song is called "Intro"|}""")]
    [InlineData("{|RUL0023:// See the site at example.org|}")]
    [InlineData("{|RUL0023:// https://example.org is the site|}")]
    public async Task ReportsACommentWithAnOpenEndAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("{|RUL0023:{|RUL0023:// the number of songs|}|}")]
    [InlineData("{|RUL0023:// the first line|}\n// of one comment\n{|RUL0023:// with an open end|}")]
    [InlineData("{|RUL0023:// No full stop|}\n\n// Another comment.")]
    [InlineData("{|RUL0023:// No full stop|}\nprivate int _count;\n// Another comment.")]
    [InlineData("{|RUL0023:// No full stop|}\n//")]
    [InlineData("//\n{|RUL0023:// lower case.|}")]
    [InlineData("private int _count; {|RUL0023:// Behind code.|}\n{|RUL0023:// on its own.|}")]
    [InlineData("{|RUL0023:// No full stop|}\n/// <summary>The count.</summary>\nprivate int _count;")]
    public async Task ReportsEachCommentOnceAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("// The number of songs.")]
    [InlineData("// The songs are all here!")]
    [InlineData("// Which songs are here?")]
    [InlineData("// The songs are these:")]
    [InlineData("// The number of songs (all of them.)")]
    [InlineData("""// The song says "stop." """)]
    [InlineData("// See https://example.org/songs")]
    [InlineData("// The list of the songs (http://example.org/songs)")]
    [InlineData("// This comment\n// runs over\n// three lines.")]
    [InlineData("    // Two comments.\n\n    // Each with its full stop.")]
    public async Task DoesNotReportASentenceOfItsOwnLineAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("// songCount starts at zero.")]
    [InlineData("// net10 is the oldest target.")]
    [InlineData("// snake_case stays as it is.")]
    [InlineData("// song.Title is never empty.")]
    [InlineData("// run() comes first.")]
    [InlineData("// songs[0] is the newest one.")]
    [InlineData("// `count` starts at zero.")]
    [InlineData("private int count;\n// count starts at zero.")]
    [InlineData("private int count;\n// count, not the total, starts at zero.")]
    public async Task DoesNotReportALowerCaseIdentifierAtTheStartAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("//")]
    [InlineData("private int _count; //")]
    [InlineData("// ------------")]
    [InlineData("//////////////")]
    [InlineData("/* 1 + 2 */")]
    public async Task DoesNotReportACommentWithoutALetterAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("// language=regex")]
    [InlineData("// lang=json,strict")]
    [InlineData("/* lang=regex */")]
    [InlineData("// ReSharper disable once UnusedMember.Local")]
    [InlineData("private int _count; // NOSONAR")]
    [InlineData("// the count stays NOSONAR")]
    [InlineData("// cspell:disable-next-line")]
    [InlineData("// @formatter:off")]
    [InlineData("// csharpier-ignore")]
    [InlineData("// spell-checker:ignore abc")]
    [InlineData("// The pattern of a version.\n// language=regex")]
    [InlineData("// ReSharper disable All\n// The names mirror a file.")]
    public async Task DoesNotReportACommentThatAToolReadsAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("// private int _count;")]
    [InlineData("private int _count; // _count = 0;")]
    [InlineData("/* private int _count; */")]
    [InlineData("// private void run()\n// {\n//     count++;\n// }")]
    [InlineData("// private void run() {")]
    public async Task DoesNotReportCommentedOutCodeAsync(string members)
        => await RunAsync(members);

    [Theory]
    [InlineData("#pragma warning disable CS0169 // the field is read by name\nprivate int _count;")]
    [InlineData("#if DEBUG // only here\n#endif // debug")]
    [InlineData("#if NEVER\n// the disabled code\n#endif")]
    [InlineData("/// <summary>the count</summary>\nprivate int _count;")]
    [InlineData("/** the count */\nprivate int _count;")]
    public async Task DoesNotReportADirectiveLineDisabledCodeOrADocumentationCommentAsync(string members)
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
