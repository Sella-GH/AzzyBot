using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// Finds the operations that are part of an expression tree, where a rule must not ask for a rewrite that the compiler rejects.
/// </summary>
internal static class ExpressionTrees
{
    /// <summary>
    /// Gets the type <c language="csharp">Expression&lt;TDelegate&gt;</c> of the compilation.
    /// </summary>
    /// <param name="compilation">The compilation.</param>
    /// <returns>The type, or <see langword="null"/> when the compilation does not reference it.</returns>
    internal static INamedTypeSymbol? GetExpressionType(Compilation compilation)
        => compilation.GetTypeByMetadataName("System.Linq.Expressions.Expression`1");

    /// <summary>
    /// Gets whether the operation is inside a lambda that the compiler turns into an expression tree.
    /// </summary>
    /// <param name="operation">The operation.</param>
    /// <param name="expressionType">The type from <see cref="GetExpressionType(Compilation)"/>.</param>
    /// <returns><see langword="true"/> for an operation in an expression tree.</returns>
    internal static bool IsInExpressionTree(IOperation operation, INamedTypeSymbol? expressionType)
    {
        if (expressionType is null)
            return false;

        for (IOperation? current = operation.Parent; current is not null; current = current.Parent)
        {
            if (current is IAnonymousFunctionOperation lambda && ConvertsToExpressionTree(lambda, expressionType))
                return true;
        }

        return false;
    }

    private static bool ConvertsToExpressionTree(IAnonymousFunctionOperation lambda, INamedTypeSymbol expressionType)
    {
        for (IOperation? current = lambda.Parent; current is not null; current = current.Parent)
        {
            ITypeSymbol? type = current switch
            {
                IConversionOperation conversion => conversion.Type,
                IDelegateCreationOperation creation => creation.Type,
                IArgumentOperation argument => argument.Parameter?.Type,
                _ => null
            };

            if (type is INamedTypeSymbol named && SymbolEqualityComparer.Default.Equals(named.OriginalDefinition, expressionType))
                return true;

            if (current is not (IConversionOperation or IDelegateCreationOperation or IArgumentOperation))
                return false;
        }

        return false;
    }
}
