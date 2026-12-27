using System.Collections.Generic;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// Reads the operations of one method, local function or lambda without those of the functions inside it.
/// </summary>
internal static class FunctionBody
{
    /// <summary>
    /// Gets every operation of the function in the order of the source.
    /// </summary>
    /// <param name="function">The operation of the function.</param>
    /// <returns>The operations below the function, without a nested function and its body.</returns>
    internal static IEnumerable<IOperation> GetOperations(IOperation function)
    {
        foreach (IOperation child in function.ChildOperations.Where(static operation => !IsNestedFunction(operation)))
        {
            yield return child;

            foreach (IOperation operation in GetOperations(child))
            {
                yield return operation;
            }
        }
    }

    /// <summary>
    /// Gets whether the operation is a function of its own.
    /// </summary>
    /// <param name="operation">The operation.</param>
    /// <returns><see langword="true"/> for a lambda and a local function.</returns>
    internal static bool IsNestedFunction(IOperation operation)
        => operation is IAnonymousFunctionOperation or ILocalFunctionOperation;

    /// <summary>
    /// Gets whether the function hands control back to its caller at this operation.
    /// </summary>
    /// <param name="operation">The operation.</param>
    /// <returns><see langword="true"/> for an <see langword="await"/>, an <c language="csharp">await foreach</c> and a <c language="csharp">yield return</c>.</returns>
    internal static bool Waits(IOperation operation)
        => operation is IAwaitOperation or IForEachLoopOperation { IsAsynchronous: true } or IReturnOperation { Kind: OperationKind.YieldReturn };

    /// <summary>
    /// Gets the value inside the conversions around it.
    /// </summary>
    /// <param name="operation">The value.</param>
    /// <returns>The first operation that is no conversion.</returns>
    internal static IOperation RemoveConversions(IOperation operation)
    {
        IOperation value = operation;
        while (value is IConversionOperation conversion)
        {
            value = conversion.Operand;
        }

        return value;
    }
}
