namespace CodeRules.Analyzers;

/// <summary>
/// The identifiers and the category of the rules of this project.
/// </summary>
internal static class DiagnosticIds
{
    /// <summary>
    /// The category of every rule.
    /// </summary>
    internal const string Category = "Style";

    /// <summary>
    /// Every body has braces, except the one-line body of an <see langword="if"/> without <see langword="else"/>, see <see cref="BracesRequiredAnalyzer"/>.
    /// </summary>
    internal const string BracesRequired = "RUL0001";

    /// <summary>
    /// A comparison of a value with constants is written as a pattern, see <see cref="RelationalPatternAnalyzer"/>.
    /// </summary>
    internal const string RelationalPattern = "RUL0002";

    /// <summary>
    /// A member exposes a read-only collection, see <see cref="ReadOnlyCollectionAnalyzer"/>.
    /// </summary>
    internal const string ReadOnlyCollection = "RUL0003";

    /// <summary>
    /// An object with an object initialiser is passed without a named local, see <see cref="ObjectInitializerArgumentAnalyzer"/>.
    /// </summary>
    internal const string ObjectInitializerArgument = "RUL0004";

    /// <summary>
    /// A method returns a named type instead of a tuple, see <see cref="TupleResultAnalyzer"/>.
    /// </summary>
    internal const string TupleResult = "RUL0005";

    /// <summary>
    /// The parentheses of a multi-line argument or parameter list are on their own lines, see <see cref="ParenthesisLayoutAnalyzer"/>.
    /// </summary>
    internal const string ParenthesisLayout = "RUL0006";

    /// <summary>
    /// The braces around a single-line body are removed, see <see cref="BracesNotNeededAnalyzer"/>.
    /// </summary>
    internal const string BracesNotNeeded = "RUL0007";

    /// <summary>
    /// A conditional expression stands on one line when it fits and over three lines otherwise, see <see cref="ConditionalLayoutAnalyzer"/>.
    /// </summary>
    internal const string ConditionalLayout = "RUL0008";

    /// <summary>
    /// A wrapped statement with an open end or a conditional expression over several lines is followed by a blank line, see <see cref="WrappedStatementBlankLineAnalyzer"/>.
    /// </summary>
    internal const string WrappedStatementBlankLine = "RUL0009";

    /// <summary>
    /// A method that checks an argument is not <see langword="async"/>, see <see cref="AsyncArgumentCheckAnalyzer"/>.
    /// </summary>
    internal const string AsyncArgumentCheck = "RUL0010";

    /// <summary>
    /// The token is the last parameter except for the progress after it, see <see cref="TokenOrderAnalyzer"/>.
    /// </summary>
    internal const string TokenOrder = "RUL0011";

    /// <summary>
    /// A task is awaited instead of returned, see <see cref="ReturnedTaskAnalyzer"/>.
    /// </summary>
    internal const string ReturnedTask = "RUL0012";

    /// <summary>
    /// A <see langword="catch"/> names the types that it handles, see <see cref="CatchFilterAnalyzer"/>.
    /// </summary>
    internal const string CatchFilter = "RUL0013";

    /// <summary>
    /// A cancellation is caught by its base type, see <see cref="CancellationCatchAnalyzer"/>.
    /// </summary>
    internal const string CancellationCatch = "RUL0014";

    /// <summary>
    /// A sealed class has a plain <c language="csharp">Dispose</c>, see <see cref="SealedDisposeAnalyzer"/>.
    /// </summary>
    internal const string SealedDispose = "RUL0015";

    /// <summary>
    /// An exception shows its own properties in <c language="csharp">ToString()</c>, see <see cref="ExceptionTextAnalyzer"/>.
    /// </summary>
    internal const string ExceptionText = "RUL0016";

    /// <summary>
    /// An exception message ends with a full stop, see <see cref="ExceptionMessageAnalyzer"/>.
    /// </summary>
    internal const string ExceptionMessage = "RUL0017";

    /// <summary>
    /// A task is awaited, returned or handed to the tracker, never discarded, see <see cref="DiscardedTaskAnalyzer"/>.
    /// </summary>
    internal const string DiscardedTask = "RUL0018";

    /// <summary>
    /// A <c language="csharp">TaskCompletionSource</c> runs its continuations asynchronously, see <see cref="CompletionSourceAnalyzer"/>.
    /// </summary>
    internal const string CompletionSource = "RUL0019";

    /// <summary>
    /// An <c language="csharp">async void</c> method has no suffix <c language="csharp">Async</c>, see <see cref="AsyncVoidNameAnalyzer"/>.
    /// </summary>
    internal const string AsyncVoidName = "RUL0020";

    /// <summary>
    /// A trim or AOT warning is suppressed in a form that the publish sees, see <see cref="TrimSuppressionAnalyzer"/>.
    /// </summary>
    internal const string TrimSuppression = "RUL0021";

    /// <summary>
    /// One <see langword="stackalloc"/> takes at most 1024 bytes, see <see cref="StackAllocationAnalyzer"/>.
    /// </summary>
    internal const string StackAllocation = "RUL0022";

    /// <summary>
    /// A comment is a line of its own that reads as a sentence, see <see cref="CommentFormAnalyzer"/>.
    /// </summary>
    internal const string CommentForm = "RUL0023";

    /// <summary>
    /// A raw string literal replaces escapes and verbatim strings, see <see cref="RawStringAnalyzer"/>.
    /// </summary>
    internal const string RawString = "RUL0024";

    /// <summary>
    /// A method that other types see has at most one <see langword="bool"/> parameter, see <see cref="BooleanParametersAnalyzer"/>.
    /// </summary>
    internal const string BooleanParameters = "RUL0025";

    /// <summary>
    /// A test that changes the state of the process runs alone, see <see cref="ProcessStateAnalyzer"/>.
    /// </summary>
    internal const string ProcessState = "RUL0026";

    /// <summary>
    /// A test method has no logic of its own, see <see cref="TestLogicAnalyzer"/>.
    /// </summary>
    internal const string TestLogic = "RUL0027";

    /// <summary>
    /// A file has no <c language="csharp">#region</c>, see <see cref="RegionAnalyzer"/>.
    /// </summary>
    internal const string Region = "RUL0028";

    /// <summary>
    /// An extension method sits in an <c language="csharp">extension</c> block, see <see cref="ExtensionMethodAnalyzer"/>.
    /// </summary>
    internal const string ExtensionMethod = "RUL0029";
}
