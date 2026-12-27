using System.Linq;
using System.Reflection;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// Decides whether a function that returns a task could be <see langword="async"/> with the same meaning.
/// </summary>
internal static class AwaitSupport
{
    /// <summary>
    /// Gets whether the language allows <see langword="async"/> and <see langword="await"/> in the function.
    /// </summary>
    /// <param name="method">The function.</param>
    /// <param name="function">The operation of the function.</param>
    /// <returns><see langword="false"/> for an accessor or an operator, a parameter by reference or of a <see langword="ref"/> <see langword="struct"/>, a synchronised method and unsafe code.</returns>
    internal static bool CanAwait(IMethodSymbol method, IOperation function)
        => method.MethodKind is MethodKind.Ordinary or MethodKind.ExplicitInterfaceImplementation or MethodKind.LocalFunction or MethodKind.AnonymousFunction
            && method.Parameters.All(static parameter => parameter.RefKind is RefKind.None && !parameter.Type.IsRefLikeType && parameter.Type.TypeKind is not (TypeKind.Pointer or TypeKind.FunctionPointer))
            && (method.IsStatic || method.ContainingType is not { IsRefLikeType: true })
            && !method.MethodImplementationFlags.HasFlag(MethodImplAttributes.Synchronized)
            && !IsUnsafe(function.Syntax);

    /// <summary>
    /// Gets whether the value is returned from a block that an <see langword="await"/> would keep open: a <see langword="try"/>, <see langword="using"/> or <see langword="lock"/>, or the rest of a block after a <see langword="using"/> declaration.
    /// </summary>
    /// <param name="value">The returned value.</param>
    /// <param name="function">The operation of the function.</param>
    /// <returns><see langword="true"/> when awaiting changes what the block covers or does not compile.</returns>
    internal static bool IsInBlockThatEndsEarly(IOperation value, IOperation function)
    {
        IOperation child = value;
        for (IOperation? current = value.Parent; current is not null && !ReferenceEquals(current, function); current = current.Parent)
        {
            if (current is ITryOperation or IUsingOperation or ILockOperation || (current is IBlockOperation block && block.Operations.TakeWhile(operation => !ReferenceEquals(operation, child)).Any(static operation => operation is IUsingDeclarationOperation)))
                return true;

            child = current;
        }

        return false;
    }

    private static bool IsUnsafe(SyntaxNode function)
        => function.DescendantNodes().Any(static node => node.IsKind(SyntaxKind.UnsafeStatement))
            || function.AncestorsAndSelf().Any(HasUnsafeModifier);

    private static bool HasUnsafeModifier(SyntaxNode node)
        => node switch
        {
            MemberDeclarationSyntax member => member.Modifiers.Any(SyntaxKind.UnsafeKeyword),
            LocalFunctionStatementSyntax local => local.Modifiers.Any(SyntaxKind.UnsafeKeyword),
            UnsafeStatementSyntax => true,
            _ => false
        };
}
