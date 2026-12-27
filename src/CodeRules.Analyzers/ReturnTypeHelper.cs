using System;

using Microsoft.CodeAnalysis;

namespace CodeRules.Analyzers;

/// <summary>
/// Looks through the wrappers of a returned type.
/// </summary>
internal static class ReturnTypeHelper
{
    private const string TaskName = "System.Threading.Tasks.Task<TResult>";
    private const string AsyncEnumerableName = "System.Collections.Generic.IAsyncEnumerable<T>";
    private const string ValueTaskName = "System.Threading.Tasks.ValueTask<TResult>";

    /// <summary>
    /// Returns the result type of a <c language="csharp">Task&lt;T&gt;</c> or <c language="csharp">ValueTask&lt;T&gt;</c>, and the type itself for every other type.
    /// </summary>
    /// <param name="type">The returned type.</param>
    /// <returns>The type that the caller works with.</returns>
    internal static ITypeSymbol Unwrap(ITypeSymbol type)
        => (type is INamedTypeSymbol { IsGenericType: true, TypeArguments.Length: 1 } named && IsTask(named))
            ? named.TypeArguments[0]
            : type;

    /// <summary>
    /// Returns the element type of an <c language="csharp">IAsyncEnumerable&lt;T&gt;</c>, and the type itself for every other type.
    /// </summary>
    /// <param name="type">The returned type.</param>
    /// <returns>The type that the caller receives one by one.</returns>
    internal static ITypeSymbol UnwrapStream(ITypeSymbol type)
        => (type is INamedTypeSymbol { IsGenericType: true, TypeArguments.Length: 1 } named && IsNamed(named, AsyncEnumerableName))
            ? named.TypeArguments[0]
            : type;

    private static bool IsTask(INamedTypeSymbol type)
        => IsNamed(type, TaskName) || IsNamed(type, ValueTaskName);

    private static bool IsNamed(INamedTypeSymbol type, string name)
        => string.Equals(type.OriginalDefinition.ToDisplayString(), name, StringComparison.Ordinal);
}
