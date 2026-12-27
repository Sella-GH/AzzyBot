using System.Linq;

using Microsoft.CodeAnalysis;

namespace CodeRules.Analyzers;

/// <summary>
/// Decides which members the exposure rules look at.
/// </summary>
internal static class ExposureHelper
{
    /// <summary>
    /// Gets whether a symbol is visible outside its own type: it is public, internal, protected or protected internal, and so is every type around it.
    /// </summary>
    /// <param name="symbol">The member.</param>
    /// <returns><see langword="true"/> when the member is part of the surface of the assembly.</returns>
    internal static bool IsExposed(ISymbol symbol)
    {
        for (ISymbol? current = symbol; current is not null and not INamespaceSymbol; current = current.ContainingType)
        {
            if (current.DeclaredAccessibility is not (Accessibility.Public or Accessibility.Internal or Accessibility.Protected or Accessibility.ProtectedOrInternal))
                return false;
        }

        return true;
    }

    /// <summary>
    /// Gets whether a member belongs to a file-local type or to a type nested in one, so only its own file can use it.
    /// </summary>
    /// <param name="symbol">The member.</param>
    /// <returns><see langword="true"/> when a type around the member has the modifier <see langword="file"/>.</returns>
    internal static bool IsFileLocal(ISymbol symbol)
    {
        for (INamedTypeSymbol? type = symbol.ContainingType; type is not null; type = type.ContainingType)
        {
            if (type.IsFileLocal)
                return true;
        }

        return false;
    }

    /// <summary>
    /// Gets whether the signature of a member is dictated by a base member or an interface, so the member cannot change it.
    /// </summary>
    /// <param name="symbol">The method or property.</param>
    /// <returns><see langword="true"/> for an override, an explicit or an implicit interface implementation and a member that the compiler declares.</returns>
    internal static bool IsDictatedByContract(ISymbol symbol)
    {
        if (symbol.IsOverride || symbol.IsImplicitlyDeclared || symbol is IMethodSymbol { ExplicitInterfaceImplementations.Length: > 0 } or IPropertySymbol { ExplicitInterfaceImplementations.Length: > 0 })
            return true;

        INamedTypeSymbol? type = symbol.ContainingType;

        return type?.AllInterfaces
            .SelectMany(contract => contract.GetMembers(symbol.Name))
            .Any(member => SymbolEqualityComparer.Default.Equals(type.FindImplementationForInterfaceMember(member), symbol)) is true;
    }
}
