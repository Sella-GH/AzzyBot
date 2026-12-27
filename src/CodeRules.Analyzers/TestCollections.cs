using System;
using System.Collections.Generic;
using System.Linq;

using Microsoft.CodeAnalysis;

namespace CodeRules.Analyzers;

/// <summary>
/// Knows which test classes of xunit run while no other test does.
/// </summary>
/// <param name="compilation">The compilation of the test project.</param>
internal sealed class TestCollections(Compilation compilation)
{
    private const string CollectionAttribute = "CollectionAttribute";
    private const string DefinitionAttribute = "CollectionDefinitionAttribute";

    private readonly bool _isSequential = compilation.Assembly.GetAttributes().Any(static attribute => IsNamed(attribute, "CollectionBehaviorAttribute") && HasFlag(attribute, "DisableTestParallelization"));
    private readonly Lazy<IReadOnlyList<object>> _aloneCollections = new(() => [.. GetTypes(compilation.Assembly.GlobalNamespace).SelectMany(GetAloneKeys)]);

    /// <summary>
    /// Gets whether the class or one that it derives from is in a collection that runs alone.
    /// </summary>
    /// <param name="type">The test class.</param>
    /// <returns><see langword="true"/> also when the whole assembly runs its tests one after the other.</returns>
    internal bool RunsAlone(INamedTypeSymbol type)
        => _isSequential || IsInAloneCollection(type);

    private bool IsInAloneCollection(INamedTypeSymbol type)
        => TestTypes.GetBaseTypes(type)
            .SelectMany(static current => current.GetAttributes())
            .Where(static attribute => IsNamed(attribute, CollectionAttribute))
            .Select(GetKey)
            .Any(key => key is not null && _aloneCollections.Value.Any(alone => IsSameKey(alone, key)));

    /// <summary>
    /// Gets the names under which a class can join the collection that the type defines, which are its text and the type itself.
    /// </summary>
    private static IEnumerable<object> GetAloneKeys(INamedTypeSymbol type)
    {
        AttributeData? definition = type.GetAttributes().FirstOrDefault(static attribute => IsNamed(attribute, DefinitionAttribute));
        if (definition is null || !HasFlag(definition, "DisableParallelization"))
            yield break;

        yield return type;

        if (GetKey(definition) is { } name)
            yield return name;
    }

    /// <summary>
    /// Gets the text or the type in the attribute, also the type argument of <c language="csharp">[Collection&lt;T&gt;]</c>.
    /// </summary>
    private static object? GetKey(AttributeData attribute)
        => attribute switch
        {
            { ConstructorArguments: [{ Value: { } value }, ..] } => value,
            { AttributeClass.TypeArguments: [{ } type] } => type,
            _ => null
        };

    private static bool IsSameKey(object left, object right)
        => (left, right) switch
        {
            (string leftName, string rightName) => string.Equals(leftName, rightName, StringComparison.Ordinal),
            (ISymbol leftType, ISymbol rightType) => SymbolEqualityComparer.Default.Equals(leftType, rightType),
            _ => false
        };

    private static bool HasFlag(AttributeData attribute, string name)
        => attribute.NamedArguments.Any(argument => string.Equals(argument.Key, name, StringComparison.Ordinal) && argument.Value.Value is true);

    private static bool IsNamed(AttributeData attribute, string name)
        => string.Equals(attribute.AttributeClass?.ContainingNamespace?.ToDisplayString(), "Xunit", StringComparison.Ordinal) && string.Equals(attribute.AttributeClass?.Name, name, StringComparison.Ordinal);

    private static IEnumerable<INamedTypeSymbol> GetTypes(INamespaceOrTypeSymbol container)
    {
        foreach (INamespaceOrTypeSymbol member in container.GetMembers().OfType<INamespaceOrTypeSymbol>())
        {
            if (member is INamedTypeSymbol type)
                yield return type;

            foreach (INamedTypeSymbol nested in GetTypes(member))
            {
                yield return nested;
            }
        }
    }
}
