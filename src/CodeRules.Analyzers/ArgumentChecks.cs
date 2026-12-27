using System;
using System.Collections.Generic;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// Finds the checks of an argument in the body of a method, a local function or a lambda.
/// </summary>
/// <remarks>
/// A check is a call of a throw helper with a parameter of the function, or a <see langword="throw"/> of a new <see cref="ArgumentException"/> or a type derived from it.
/// A throw helper is a static method without a result that takes the name of the argument as <c language="csharp">string paramName</c>, as <see cref="ArgumentException"/> and its subclasses have them.
/// A check inside a <see langword="try"/> block with a <see langword="catch"/> does not count, because its exception may never reach the caller.
/// </remarks>
/// <param name="compilation">The compilation.</param>
internal sealed class ArgumentChecks(Compilation compilation)
{
    private const string NameParameter = "paramName";

    private readonly INamedTypeSymbol? _argumentException = compilation.GetTypeByMetadataName("System.ArgumentException");

    /// <summary>
    /// Gets whether the function checks an argument.
    /// </summary>
    /// <param name="function">The operation of the function.</param>
    /// <returns><see langword="true"/> when at least one check is in the body.</returns>
    internal bool HasCheck(IOperation function)
        => FunctionBody.GetOperations(function).Any(IsCheck);

    /// <summary>
    /// Gets whether the function checks an argument before it waits for the first time.
    /// A later check cannot move in front of the waiting, so it is no check of the call.
    /// </summary>
    /// <param name="function">The operation of the function.</param>
    /// <returns><see langword="true"/> when at least one check is in front of the first <see langword="await"/>.</returns>
    internal bool HasCheckBeforeWaiting(IOperation function)
    {
        IReadOnlyList<IOperation> operations = [.. FunctionBody.GetOperations(function)];
        int firstWait = operations
            .Where(FunctionBody.Waits)
            .Select(static operation => operation.Syntax.SpanStart)
            .DefaultIfEmpty(int.MaxValue)
            .Min();

        return operations.Any(operation => operation.Syntax.SpanStart < firstWait && IsCheck(operation));
    }

    private bool IsCheck(IOperation operation)
        => ThrowsForArgument(operation) && !IsCaught(operation);

    private bool ThrowsForArgument(IOperation operation)
        => operation switch
        {
            IInvocationOperation call => IsThrowHelper(call),
            IThrowOperation thrown => ThrowsArgumentException(thrown),
            _ => false
        };

    private static bool IsThrowHelper(IInvocationOperation call)
        => call.TargetMethod is { IsStatic: true, ReturnsVoid: true } method
            && method.Parameters.Any(static parameter => parameter.Type.SpecialType is SpecialType.System_String && string.Equals(parameter.Name, NameParameter, StringComparison.Ordinal))
            && call.Arguments.Any(static argument => argument.Value.DescendantsAndSelf().OfType<IParameterReferenceOperation>().Any());

    private bool ThrowsArgumentException(IThrowOperation thrown)
    {
        if (thrown.Exception is null || _argumentException is null)
            return false;

        IOperation created = FunctionBody.RemoveConversions(thrown.Exception);
        if (created is not IObjectCreationOperation)
            return false;

        for (ITypeSymbol? type = created.Type; type is not null; type = type.BaseType)
        {
            if (SymbolEqualityComparer.Default.Equals(type, _argumentException))
                return true;
        }

        return false;
    }

    private static bool IsCaught(IOperation operation)
    {
        IOperation child = operation;
        for (IOperation? current = operation.Parent; current is not null && !FunctionBody.IsNestedFunction(current); current = current.Parent)
        {
            if (current is ITryOperation { Catches.Length: > 0 } attempt && ReferenceEquals(attempt.Body, child))
                return true;

            child = current;
        }

        return false;
    }
}
