using System;
using System.Collections.Generic;
using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.Diagnostics;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0003: reports a method or operator that returns, and a property or field that exposes, a mutable collection (an array, <c language="csharp">List&lt;T&gt;</c>, <c language="csharp">Dictionary&lt;TKey, TValue&gt;</c> and the like)
/// from a public, protected or internal member, where a read-only interface such as <c language="csharp">IReadOnlyList&lt;T&gt;</c> fits.
/// A conversion operator is told an immutable type instead, because C# allows no conversion to an interface.
/// A <c language="csharp">Task&lt;T&gt;</c> or <c language="csharp">ValueTask&lt;T&gt;</c> result counts as the type it wraps.
/// </summary>
/// <remarks>
/// Skipped: test projects (<c language="xml">IsTestProject</c>), byte arrays (binary data), members that an override or an interface dictates, an extension method that returns the type that it extends (see <see cref="MutableCollectionTypes.IsFluent"/>),
/// an operator whose result C# requires to be the type itself (see <see cref="ReturnsRequiredType"/>),
/// and properties with a public setter of a type that a <c language="csharp">[JsonSerializable]</c> attribute of the same compilation registers when the type has no <c language="csharp">[JsonConstructor]</c>,
/// because the serialiser fills such a type through its setters.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class ReadOnlyCollectionAnalyzer : DiagnosticAnalyzer
{
    private const string JsonSerializerContextName = "System.Text.Json.Serialization.JsonSerializerContext";
    private const string JsonSerializableName = "System.Text.Json.Serialization.JsonSerializableAttribute";
    private const string JsonConstructorName = "System.Text.Json.Serialization.JsonConstructorAttribute";
    private const string InterfaceAdvice = "a read-only interface such as IReadOnlyList<T> or IReadOnlyDictionary<TKey, TValue>";
    private const string ConversionAdvice = "an immutable type such as ImmutableArray<T> or ImmutableDictionary<TKey, TValue>";

    private static readonly SymbolDisplayFormat OperatorName = new(miscellaneousOptions: SymbolDisplayMiscellaneousOptions.UseSpecialTypes);

    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.ReadOnlyCollection,
        "Read-only collection",
        "'{0}' exposes the mutable type '{1}', use {2}",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "A caller must not change what a member returns, so a collection is returned and exposed as a read-only interface, or as an immutable type by a conversion operator."
    );

    /// <inheritdoc/>
    public override ImmutableArray<DiagnosticDescriptor> SupportedDiagnostics
        => [Rule];

    /// <inheritdoc/>
    public override void Initialize(AnalysisContext context)
    {
        context.ConfigureGeneratedCodeAnalysis(GeneratedCodeAnalysisFlags.None);
        context.EnableConcurrentExecution();
        context.RegisterCompilationStartAction(OnCompilationStart);
    }

    private static void OnCompilationStart(CompilationStartAnalysisContext context)
    {
        if (TestProjectDetector.IsTestProject(context.Options))
            return;

        // Walking the assembly for the registered types costs, so it happens once and only when a mutable collection is found.
        Lazy<ImmutableHashSet<ISymbol>> registeredTypes = new(() => GetJsonRegisteredTypes(context.Compilation.Assembly.GlobalNamespace), isThreadSafe: true);

        MutableCollectionTypes collections = new(context.Compilation);

        context.RegisterSymbolAction(symbolContext => AnalyzeSymbol(in symbolContext, collections, registeredTypes), SymbolKind.Method, SymbolKind.Property, SymbolKind.Field);
    }

    private static void AnalyzeSymbol(in SymbolAnalysisContext context, MutableCollectionTypes collections, Lazy<ImmutableHashSet<ISymbol>> registeredTypes)
    {
        ISymbol symbol = context.Symbol;
        ITypeSymbol? exposed = symbol switch
        {
            // The implementing part of a partial member repeats the type of the defining part, which is reported.
            IMethodSymbol { PartialDefinitionPart: not null } or IPropertySymbol { PartialDefinitionPart: not null } => null,
            IMethodSymbol { MethodKind: MethodKind.Ordinary or MethodKind.UserDefinedOperator or MethodKind.Conversion } method => method.ReturnType,
            IPropertySymbol property => property.Type,
            IFieldSymbol { IsImplicitlyDeclared: false } field => field.Type,
            _ => null
        };

        if (exposed is null || symbol.Locations.IsEmpty || !symbol.Locations[0].IsInSource || !ExposureHelper.IsExposed(symbol))
            return;

        exposed = ReturnTypeHelper.Unwrap(exposed);
        if (!collections.IsMutable(exposed) || (symbol is not IFieldSymbol && ExposureHelper.IsDictatedByContract(symbol)))
            return;

        if (symbol is IMethodSymbol returning && (MutableCollectionTypes.IsFluent(returning, exposed) || ReturnsRequiredType(returning)))
            return;

        if (symbol is IPropertySymbol { SetMethod.DeclaredAccessibility: Accessibility.Public } && IsFilledBySerializer(symbol.ContainingType, registeredTypes.Value))
            return;

        // The name of an operator is one such as 'op_Addition', which nobody writes.
        string name = (symbol is IMethodSymbol { MethodKind: not MethodKind.Ordinary })
            ? symbol.ToDisplayString(OperatorName)
            : symbol.Name;

        string advice = (symbol is IMethodSymbol { MethodKind: MethodKind.Conversion })
            ? ConversionAdvice
            : InterfaceAdvice;

        context.ReportDiagnostic(Diagnostic.Create(Rule, symbol.Locations[0], name, exposed.ToDisplayString(SymbolDisplayFormat.MinimallyQualifiedFormat), advice));
    }

    /// <summary>
    /// Gets whether C# leaves the operator no other result: <c language="csharp">++</c> and <c language="csharp">--</c> return the type itself or one that derives from it,
    /// and a conversion converts from or to the type that declares it, which a <see cref="System.Threading.Tasks.Task{TResult}"/> of that type is not.
    /// </summary>
    private static bool ReturnsRequiredType(IMethodSymbol method)
        => (method.MethodKind is MethodKind.Conversion && SymbolEqualityComparer.Default.Equals(method.ContainingType, method.ReturnType))
            || (method.MethodKind is MethodKind.UserDefinedOperator && SyntaxFacts.GetOperatorKind(method.Name) is SyntaxKind.PlusPlusToken or SyntaxKind.MinusMinusToken);

    private static bool IsFilledBySerializer(INamedTypeSymbol type, ImmutableHashSet<ISymbol> registeredTypes)
        => registeredTypes.Contains(type.OriginalDefinition)
            && !type.InstanceConstructors.SelectMany(static constructor => constructor.GetAttributes()).Any(static attribute => IsNamed(attribute.AttributeClass, JsonConstructorName));

    /// <summary>
    /// Collects the types of the <c language="csharp">[JsonSerializable(typeof(T))]</c> attributes on the <c language="csharp">JsonSerializerContext</c> classes of the assembly.
    /// </summary>
    private static ImmutableHashSet<ISymbol> GetJsonRegisteredTypes(INamespaceSymbol root)
    {
        ImmutableHashSet<ISymbol>.Builder registered = ImmutableHashSet.CreateBuilder<ISymbol>(SymbolEqualityComparer.Default);
        Stack<INamespaceOrTypeSymbol> pending = [];
        pending.Push(root);

        while (pending.Count is > 0)
        {
            foreach (ISymbol member in pending.Pop().GetMembers())
            {
                if (member is INamespaceOrTypeSymbol container)
                    pending.Push(container);

                if (member is INamedTypeSymbol type && InheritsFrom(type, JsonSerializerContextName))
                    AddRegisteredTypes(type, registered);
            }
        }

        return registered.ToImmutable();
    }

    private static void AddRegisteredTypes(INamedTypeSymbol contextType, ImmutableHashSet<ISymbol>.Builder registered)
    {
        IEnumerable<INamedTypeSymbol> registeredTypes = contextType.GetAttributes()
            .Where(static attribute => IsNamed(attribute.AttributeClass, JsonSerializableName) && attribute.ConstructorArguments.Length is > 0)
            .Select(static attribute => attribute.ConstructorArguments[0].Value)
            .OfType<INamedTypeSymbol>();

        foreach (INamedTypeSymbol registeredType in registeredTypes)
        {
            registered.Add(registeredType.OriginalDefinition);
        }
    }

    private static bool InheritsFrom(INamedTypeSymbol type, string baseTypeName)
    {
        for (INamedTypeSymbol? current = type.BaseType; current is not null; current = current.BaseType)
        {
            if (IsNamed(current, baseTypeName))
                return true;
        }

        return false;
    }

    private static bool IsNamed(INamedTypeSymbol? type, string fullName)
        => type is not null && string.Equals(type.ToDisplayString(), fullName, StringComparison.Ordinal);
}
