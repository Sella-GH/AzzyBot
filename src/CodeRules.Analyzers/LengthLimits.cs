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
    /// <returns><see langword="false"/> also for a length without a number to compare, such as one from a call alone that is no <c language="csharp">Min</c> or <c language="csharp">Clamp</c> with a constant.</returns>
    internal bool HasLimit(ExpressionSyntax length)
    {
        IReadOnlyList<ExpressionSyntax> parts = [.. length
            .DescendantNodesAndSelf(node => !IsNumber(node) && !HoldsLimit(node))
            .OfType<ExpressionSyntax>()
            .Where(node => HoldsLimit(node) || (IsNumber(node) && !IsConstant(node)))];

        return parts.Count is > 0 && parts.All(part => HoldsLimit(part) || IsCompared(part) || IsDeclaredWithLimit(part));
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
            || ((node is IdentifierNameSyntax or MemberAccessExpressionSyntax) && GetNumberType(model.GetSymbolInfo(node, cancellationToken).Symbol) is { SpecialType: (>= SpecialType.System_SByte and <= SpecialType.System_UInt64) or SpecialType.System_IntPtr or SpecialType.System_UIntPtr });

    private static ITypeSymbol? GetNumberType(ISymbol? symbol)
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
