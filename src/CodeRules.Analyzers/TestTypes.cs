using System;
using System.Collections.Generic;
using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;

namespace CodeRules.Analyzers;

/// <summary>
/// Recognises the test methods and the test classes of xunit, NUnit and the Unity test framework by their attributes.
/// </summary>
internal static class TestTypes
{
    private static readonly ImmutableHashSet<string> TestAttributes = ImmutableHashSet.Create
    (
        StringComparer.Ordinal,
        "Xunit.FactAttribute",
        "NUnit.Framework.TestAttribute",
        "NUnit.Framework.TestCaseAttribute",
        "NUnit.Framework.TestCaseSourceAttribute",
        "NUnit.Framework.TheoryAttribute",
        "UnityEngine.TestTools.UnityTestAttribute"
    );

    /// <summary>
    /// Gets whether the method is a test.
    /// </summary>
    /// <param name="method">The method.</param>
    /// <returns><see langword="true"/> for a method with the attribute of a test or one derived from it, such as <c language="csharp">[Theory]</c>.</returns>
    internal static bool IsTest(IMethodSymbol method)
        => method.GetAttributes().Any(static attribute => GetBaseTypes(attribute.AttributeClass).Any(static type => TestAttributes.Contains(type.ToDisplayString())));

    /// <summary>
    /// Gets whether the type declares a test.
    /// </summary>
    /// <param name="type">The type.</param>
    /// <returns><see langword="true"/> for a type with at least one test method of its own.</returns>
    internal static bool IsTestClass(INamedTypeSymbol type)
        => type.GetMembers().OfType<IMethodSymbol>().Any(IsTest);

    /// <summary>
    /// Gets the type and every type that it derives from.
    /// </summary>
    /// <param name="type">The type.</param>
    /// <returns>The types from the type itself up to <see cref="object"/>.</returns>
    internal static IEnumerable<INamedTypeSymbol> GetBaseTypes(INamedTypeSymbol? type)
    {
        for (INamedTypeSymbol? current = type; current is not null; current = current.BaseType)
        {
            yield return current;
        }
    }
}
