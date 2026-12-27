using System;

using Microsoft.CodeAnalysis;

namespace CodeRules.Analyzers;

/// <summary>
/// Knows which types are exceptions.
/// </summary>
/// <param name="compilation">The compilation.</param>
internal sealed class ExceptionTypes(Compilation compilation)
{
    private readonly INamedTypeSymbol? _exception = compilation.GetTypeByMetadataName("System.Exception");
    private readonly INamedTypeSymbol? _systemException = compilation.GetTypeByMetadataName("System.SystemException");

    /// <summary>
    /// Gets whether a <see langword="catch"/> of the type takes every failure.
    /// </summary>
    /// <param name="type">The type that the <see langword="catch"/> names.</param>
    /// <returns><see langword="true"/> for <see cref="Exception"/> and <see cref="SystemException"/>.</returns>
    internal bool IsGeneral(ITypeSymbol? type)
        => type is not null && (SymbolEqualityComparer.Default.Equals(type, _exception) || SymbolEqualityComparer.Default.Equals(type, _systemException));

    /// <summary>
    /// Gets whether the type is an exception.
    /// </summary>
    /// <param name="type">The type.</param>
    /// <returns><see langword="true"/> for <see cref="Exception"/> and every type derived from it.</returns>
    internal bool IsException(ITypeSymbol? type)
    {
        for (ITypeSymbol? current = type; current is not null; current = current.BaseType)
        {
            if (SymbolEqualityComparer.Default.Equals(current, _exception))
                return true;
        }

        return false;
    }
}
