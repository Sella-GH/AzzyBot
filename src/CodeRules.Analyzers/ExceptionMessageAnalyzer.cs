using System;
using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0017: reports the message of a new exception that stands in the code as text and does not end like a sentence.
/// </summary>
/// <remarks>
/// It checks the last part of a literal, an interpolated text and a text joined with <c language="csharp">+</c>, also in a call of a base constructor.
/// Skipped: test projects, an empty message, a message from a constant or a variable, and one that ends with the <c language="csharp">Message</c> of something else, which has its own full stop.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class ExceptionMessageAnalyzer : DiagnosticAnalyzer
{
    private const string MessageParameter = "message";

    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.ExceptionMessage,
        "Exception message without a full stop",
        "End the exception message with a full stop",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "A developer reads the message first, often without the code, so it is a whole sentence that says what failed."
    );

    /// <inheritdoc/>
    public override ImmutableArray<DiagnosticDescriptor> SupportedDiagnostics
        => [Rule];

    /// <inheritdoc/>
    public override void Initialize(AnalysisContext context)
    {
        context.ConfigureGeneratedCodeAnalysis(GeneratedCodeAnalysisFlags.None);
        context.EnableConcurrentExecution();
        context.RegisterCompilationStartAction(OnCompilationStart);
    }

    private static void OnCompilationStart(CompilationStartAnalysisContext context)
    {
        if (TestProjectDetector.IsTestProject(context.Options))
            return;

        ExceptionTypes types = new(context.Compilation);

        context.RegisterOperationAction(operationContext => AnalyzeCreation(in operationContext, types), OperationKind.ObjectCreation);
        context.RegisterOperationAction(operationContext => AnalyzeCall(in operationContext, types), OperationKind.Invocation);
    }

    private static void AnalyzeCreation(in OperationAnalysisContext context, ExceptionTypes types)
    {
        if (context.Operation is IObjectCreationOperation creation && types.IsException(creation.Type))
            AnalyzeArguments(in context, creation.Arguments);
    }

    private static void AnalyzeCall(in OperationAnalysisContext context, ExceptionTypes types)
    {
        if (context.Operation is IInvocationOperation { TargetMethod.MethodKind: MethodKind.Constructor } call && types.IsException(call.TargetMethod.ContainingType))
            AnalyzeArguments(in context, call.Arguments);
    }

    private static void AnalyzeArguments(in OperationAnalysisContext context, in ImmutableArray<IArgumentOperation> arguments)
    {
        IArgumentOperation? message = arguments.FirstOrDefault(static argument => argument is { ArgumentKind: ArgumentKind.Explicit, Parameter.Type.SpecialType: SpecialType.System_String } && string.Equals(argument.Parameter.Name, MessageParameter, StringComparison.Ordinal));
        if (message is not null && EndsOpen(message.Value))
            context.ReportDiagnostic(Diagnostic.Create(Rule, message.Value.Syntax.GetLocation()));
    }

    /// <summary>
    /// Gets whether a text that is written at this place ends without a full stop.
    /// </summary>
    private static bool EndsOpen(IOperation text)
        => FunctionBody.RemoveConversions(text) switch
        {
            ILiteralOperation { ConstantValue.Value: string literal } => IsOpen(literal),
            IInterpolatedStringOperation { Parts: [.., IInterpolatedStringTextOperation last] } => EndsOpen(last.Text),
            IInterpolatedStringOperation { Parts: [.., IInterpolationOperation last] } => EndsWithOpenValue(last.Expression),
            IBinaryOperation { OperatorKind: BinaryOperatorKind.Add } joined => EndsOpen(joined.RightOperand) || EndsWithOpenValue(joined.RightOperand),
            _ => false
        };

    /// <summary>
    /// Gets whether the value at the end of a text leaves the sentence open.
    /// The message of something else ends its own sentence, so a full stop after it would be a second one.
    /// </summary>
    private static bool EndsWithOpenValue(IOperation value)
        => FunctionBody.RemoveConversions(value) switch
        {
            { ConstantValue.Value: string constant } => IsOpen(constant),
            IPropertyReferenceOperation { Property.Name: nameof(Exception.Message) } => false,
            IInterpolatedStringOperation or IBinaryOperation { OperatorKind: BinaryOperatorKind.Add } => EndsOpen(value),
            _ => true
        };

    private static bool IsOpen(string text)
        => text.Length is > 0 && text[^1] is not ('.' or '!' or '?');
}
