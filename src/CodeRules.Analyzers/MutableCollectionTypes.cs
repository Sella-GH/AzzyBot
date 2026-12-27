using System;
using System.Collections.Generic;
using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;

namespace CodeRules.Analyzers;

/// <summary>
/// Tells a mutable collection type from a read-only one for one compilation.
/// </summary>
internal sealed class MutableCollectionTypes
{
    private const string CollectionsNamespace = "System.Collections";

    /// <summary>
    /// The mutable interfaces, and the two types that implement none of them.
    /// </summary>
    private static readonly string[] MutableTypeNames =
    [
        "System.Collections.Generic.ICollection`1",
        "System.Collections.Generic.IDictionary`2",
        "System.Collections.Generic.IList`1",
        "System.Collections.Generic.ISet`1",
        "System.Collections.Generic.Queue`1",
        "System.Collections.Generic.Stack`1",
        "System.Collections.IDictionary",
        "System.Collections.IList"
    ];

    private static readonly HashSet<string> ReadOnlyTypeNames =
    [
        with(StringComparer.Ordinal),
        "System.Collections.ObjectModel.ReadOnlyCollection<T>",
        "System.Collections.ObjectModel.ReadOnlyDictionary<TKey, TValue>",
        "System.Collections.ObjectModel.ReadOnlySet<T>"
    ];

    private static readonly HashSet<string> ReadOnlyNamespaces =
    [
        with(StringComparer.Ordinal),
        "System.Collections.Frozen",
        "System.Collections.Immutable"
    ];

    private readonly ImmutableHashSet<ISymbol> _mutableTypes;

    /// <summary>
    /// Looks up the mutable collection types of a compilation.
    /// </summary>
    /// <param name="compilation">The compilation.</param>
    internal MutableCollectionTypes(Compilation compilation)
        => _mutableTypes = MutableTypeNames
            .SelectMany(name => compilation.GetTypesByMetadataName(name))
            .ToImmutableHashSet<ISymbol>(SymbolEqualityComparer.Default);

    /// <summary>
    /// Gets whether a caller can change the collection: an array except one of bytes, which is binary data, a mutable collection interface,
    /// or a type that implements one and is no read-only, immutable or frozen collection.
    /// </summary>
    /// <param name="type">The exposed type.</param>
    /// <returns><see langword="true"/> for a mutable collection.</returns>
    internal bool IsMutable(ITypeSymbol type)
        => type switch
        {
            IArrayTypeSymbol array => array.ElementType.SpecialType is not SpecialType.System_Byte,
            INamedTypeSymbol named => !IsReadOnly(named) && (IsKnown(named) || named.AllInterfaces.Any(IsKnown)),
            _ => false
        };

    /// <summary>
    /// Gets whether a method hands back the object that it extends, as the registration methods of a service collection do, so that calls can follow each other.
    /// An extension of an array or of a type from <c language="csharp">System.Collections</c> is not one of them.
    /// </summary>
    /// <param name="method">The method.</param>
    /// <param name="returned">The type that the method returns.</param>
    /// <returns><see langword="true"/> for an extension method that returns the type that it extends.</returns>
    internal static bool IsFluent(IMethodSymbol method, ITypeSymbol returned)
    {
        ITypeSymbol? extended = (method.IsExtensionMethod)
            ? method.Parameters[0].Type
            : method.ContainingType?.ExtensionParameter?.Type;

        return returned is INamedTypeSymbol { ContainingNamespace: { } origin }
            && !origin.ToDisplayString().StartsWith(CollectionsNamespace, StringComparison.Ordinal)
            && SymbolEqualityComparer.Default.Equals(extended, returned);
    }

    private static bool IsReadOnly(INamedTypeSymbol type)
    {
        for (INamedTypeSymbol? current = type; current is not null; current = current.BaseType)
        {
            if (ReadOnlyTypeNames.Contains(current.OriginalDefinition.ToDisplayString()))
                return true;

            // A nested Builder of an immutable collection is mutable.
            if (current is { ContainingType: null, ContainingNamespace: { } origin } && ReadOnlyNamespaces.Contains(origin.ToDisplayString()))
                return true;
        }

        return false;
    }

    private bool IsKnown(INamedTypeSymbol type)
        => _mutableTypes.Contains(type.OriginalDefinition);
}
