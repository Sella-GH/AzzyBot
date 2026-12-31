using System;
using System.Collections.Generic;
using System.Collections.Immutable;
using System.Linq;
using System.Threading;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// Finds out whether the code in front of a place bounds a length with a constant.
/// </summary>
/// <remarks>
/// A value has a limit when one of these stands before the place in the same member:
/// a comparison with a constant above zero, also in a pattern,
/// a throw helper such as <c language="csharp">ThrowIfGreaterThan</c> with a constant,
/// or a declaration that gives it a value with a limit.
/// A call of <c language="csharp">Min</c> or <c language="csharp">Clamp</c> with a constant has a limit by itself, wherever it stands in the length.
/// An element is a number of its own, so the comparison of the element counts and not that of its index.
/// Any other call has no limit when it takes no number to compare, also when the code compares an earlier result, because the next call can give another one.
/// The condition of a conditional expression, the input of a <see langword="switch"/> expression and a <see langword="when"/> clause only choose a value, so they need no limit, and the values do.
/// The same holds for a pattern and for a <see langword="throw"/>, which gives no value at all.
/// A choice between constants has a limit by itself.
/// Neither the direction of the comparison nor the height of the limit is checked.
/// </remarks>
/// <param name="model">The semantic model of the file.</param>
/// <param name="place">The expression that uses the length.</param>
/// <param name="cancellationToken">The token of the analyser run.</param>
internal sealed class LengthLimits(SemanticModel model, SyntaxNode place, CancellationToken cancellationToken)
{
    private static readonly ImmutableHashSet<string> LimitingMethods = ImmutableHashSet.Create(StringComparer.Ordinal, "Min", "Clamp");

    private readonly IReadOnlyList<SyntaxNode> _before = [.. GetMember(place)
        .DescendantNodes()
        .Where(node => node.SpanStart < place.SpanStart)];

    /// <summary>
    /// Gets whether every number that the length depends on has a limit.
    /// </summary>
    /// <param name="length">The length.</param>
    /// <returns><see langword="false"/> also for a length without a number to compare that is no choice between constants, and for one with a call that takes no such number, such as <c language="csharp">Math.Min(length, 512) + GetLength()</c>.</returns>
    internal bool HasLimit(ExpressionSyntax length)
    {
        IReadOnlyList<ExpressionSyntax> parts = [.. GetParts(length)];

        return (parts.Count is > 0 || (!IsConstant(length) && GivesOnlyConstants(length)))
            && parts.All(part => HoldsLimit(part) || IsCompared(part) || IsDeclaredWithLimit(part))
            && !GetExpressions(length).OfType<InvocationExpressionSyntax>().Any(IsNumberWithoutPart);
    }

    /// <summary>
    /// Gets the value of a constant in the type that its place needs, so that a <see langword="byte"/> is an <see langword="int"/> where the code compares or allocates with one.
    /// </summary>
    /// <param name="model">The semantic model of the file.</param>
    /// <param name="expression">The expression.</param>
    /// <param name="cancellationToken">The token of the analyser run.</param>
    /// <returns><see langword="null"/> for an expression that is no constant.</returns>
    internal static object? GetConstant(SemanticModel model, ExpressionSyntax expression, CancellationToken cancellationToken)
        => (model.GetOperation(expression, cancellationToken)?.Parent is IConversionOperation { IsImplicit: true, ConstantValue: { HasValue: true, Value: { } converted } })
            ? converted
            : model.GetConstantValue(expression, cancellationToken).Value;

    /// <summary>
    /// Gets the parts of a length that need a limit or have one by themselves.
    /// </summary>
    private IEnumerable<ExpressionSyntax> GetParts(ExpressionSyntax length)
        => GetExpressions(length).Where(node => HoldsLimit(node) || (IsNumber(node) && !IsConstant(node)));

    private IEnumerable<ExpressionSyntax> GetExpressions(ExpressionSyntax length)
        => length
            .DescendantNodesAndSelf(node => !IsNumber(node) && !HoldsLimit(node) && !IsSkipped(node, length))
            .OfType<ExpressionSyntax>()
            .Where(node => !IsSkipped(node, length));

    private static bool IsSkipped(SyntaxNode node, ExpressionSyntax length)
        => node != length && (node is ThrowExpressionSyntax or PatternSyntax || OnlyChooses(node));

    /// <summary>
    /// Says whether an expression only chooses between values and gives none itself.
    /// </summary>
    private static bool OnlyChooses(SyntaxNode node)
        => node.Parent switch
        {
            ConditionalExpressionSyntax choice => node == choice.Condition,
            SwitchExpressionSyntax choice => node == choice.GoverningExpression,
            WhenClauseSyntax => true,
            _ => false
        };

    /// <summary>
    /// Says whether every value that an expression can give comes from constants, so that <c language="csharp">length > 3 ? 2 : 1</c> has a limit although it holds no part.
    /// </summary>
    private bool GivesOnlyConstants(ExpressionSyntax expression)
        => IsConstant(expression)
            || expression switch
            {
                ConditionalExpressionSyntax choice => GivesOnlyConstants(choice.WhenTrue) && GivesOnlyConstants(choice.WhenFalse),
                SwitchExpressionSyntax choice => choice.Arms.All(arm => GivesOnlyConstants(arm.Expression)),
                BinaryExpressionSyntax calculation => GivesOnlyConstants(calculation.Left) && GivesOnlyConstants(calculation.Right),
                ParenthesizedExpressionSyntax group => GivesOnlyConstants(group.Expression),
                CastExpressionSyntax cast => GivesOnlyConstants(cast.Expression),
                CheckedExpressionSyntax group => GivesOnlyConstants(group.Expression),
                ThrowExpressionSyntax => true,
                _ => false
            };

    /// <summary>
    /// Says whether a call gives a number and holds no part, so that nothing says how large the number is.
    /// </summary>
    /// <remarks>
    /// A call with a part inside it, such as <c language="csharp">Math.Max(length, 16)</c>, is judged by that part, because its code is out of sight.
    /// </remarks>
    private bool IsNumberWithoutPart(InvocationExpressionSyntax call)
        => IsNumberType(model.GetTypeInfo(call, cancellationToken).Type) && !GetParts(call).Any();

    private static SyntaxNode GetMember(SyntaxNode node)
        => node.Ancestors().FirstOrDefault(static ancestor => ancestor is MemberDeclarationSyntax and not GlobalStatementSyntax) ?? node.AncestorsAndSelf().Last();

    /// <summary>
    /// Says whether a node is a number that needs a limit of its own.
    /// </summary>
    /// <remarks>
    /// A limit of an index says nothing about the element, so the walk stops at an element as it does at a name.
    /// </remarks>
    private bool IsNumber(SyntaxNode node)
        => node is ElementAccessExpressionSyntax
            || ((node is IdentifierNameSyntax or MemberAccessExpressionSyntax) && IsNumberType(GetValueType(model.GetSymbolInfo(node, cancellationToken).Symbol)));

    private static bool IsNumberType(ITypeSymbol? type)
        => type is { SpecialType: (>= SpecialType.System_SByte and <= SpecialType.System_UInt64) or SpecialType.System_IntPtr or SpecialType.System_UIntPtr };

    private static ITypeSymbol? GetValueType(ISymbol? symbol)
        => symbol switch
        {
            ILocalSymbol local => local.Type,
            IParameterSymbol parameter => parameter.Type,
            IFieldSymbol field => field.Type,
            IPropertySymbol property => property.Type,
            _ => null
        };

    private bool HoldsLimit(SyntaxNode node)
        => node is InvocationExpressionSyntax { Expression: MemberAccessExpressionSyntax { Name.Identifier.ValueText: { } name } } call && LimitingMethods.Contains(name) && call.ArgumentList.Arguments.Any(argument => IsConstant(argument.Expression));

    private bool IsCompared(ExpressionSyntax number)
        => _before.Any(node => node switch
        {
            BinaryExpressionSyntax comparison when IsRelational(comparison)
                => (Names(comparison.Left, number) && IsUpperLimit(comparison.Right)) || (Names(comparison.Right, number) && IsUpperLimit(comparison.Left)),
            IsPatternExpressionSyntax match
                => Names(match.Expression, number) && match.Pattern.DescendantNodesAndSelf().OfType<RelationalPatternSyntax>().Any(pattern => IsUpperLimit(pattern.Expression)),
            InvocationExpressionSyntax { Expression: MemberAccessExpressionSyntax { Name.Identifier.ValueText: { } name } } call
                => name.StartsWith("ThrowIfGreaterThan", StringComparison.Ordinal) && call.ArgumentList.Arguments is [{ } value, { } limit, ..] && Names(value.Expression, number) && IsUpperLimit(limit.Expression),
            _ => false
        });

    private bool IsDeclaredWithLimit(ExpressionSyntax number)
        => _before
            .OfType<VariableDeclaratorSyntax>()
            .Any(declaration => declaration.Initializer is { Value: { } value } && number is IdentifierNameSyntax name && string.Equals(declaration.Identifier.ValueText, name.Identifier.ValueText, StringComparison.Ordinal) && !declaration.Span.Contains(number.Span) && HasLimit(value));

    private static bool IsRelational(BinaryExpressionSyntax comparison)
        => comparison.Kind() is SyntaxKind.LessThanExpression or SyntaxKind.LessThanOrEqualExpression or SyntaxKind.GreaterThanExpression or SyntaxKind.GreaterThanOrEqualExpression;

    private static bool Names(ExpressionSyntax expression, ExpressionSyntax number)
        => expression.DescendantNodesAndSelf().Any(node => SyntaxFactory.AreEquivalent(node, number));

    private bool IsConstant(ExpressionSyntax expression)
        => model.GetConstantValue(expression, cancellationToken).HasValue;

    private bool IsUpperLimit(ExpressionSyntax expression)
        => GetConstant(model, expression, cancellationToken) is not (null or 0 or 0L or 0U or 0UL or < 0 or < 0L);
}
