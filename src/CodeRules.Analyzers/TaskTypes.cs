using System;
using System.Collections.Immutable;
using System.Linq;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// Knows the task types of the framework and what a function that returns one gives back.
/// </summary>
/// <param name="compilation">The compilation.</param>
internal sealed class TaskTypes(Compilation compilation)
{
    private static readonly ImmutableHashSet<string> CompletedFactories = ImmutableHashSet.Create(StringComparer.Ordinal, "FromResult", "FromException", "FromCanceled");
    private readonly ImmutableHashSet<ISymbol?> _tasks = Find(compilation, "System.Threading.Tasks.Task", "System.Threading.Tasks.Task`1");
    private readonly ImmutableHashSet<ISymbol?> _valueTasks = Find(compilation, "System.Threading.Tasks.ValueTask", "System.Threading.Tasks.ValueTask`1");

    /// <summary>
    /// Gets whether the type is a task with or without a result.
    /// </summary>
    /// <param name="type">The type.</param>
    /// <returns><see langword="true"/> for <c language="csharp">Task</c>, <c language="csharp">Task&lt;T&gt;</c>, <c language="csharp">ValueTask</c> and <c language="csharp">ValueTask&lt;T&gt;</c>.</returns>
    internal bool IsTask(ITypeSymbol? type)
        => _tasks.Contains(type?.OriginalDefinition) || _valueTasks.Contains(type?.OriginalDefinition);

    /// <summary>
    /// Gets whether the returned value could be awaited where it is returned.
    /// </summary>
    /// <param name="value">The returned value without its conversions.</param>
    /// <returns><see langword="false"/> for <see langword="null"/>, <see langword="default"/>, a <see langword="throw"/> and a value of another type.</returns>
    internal bool CanBeAwaited(IOperation value)
        => value is not (IDefaultValueOperation or IThrowOperation) && value.ConstantValue is not { HasValue: true, Value: null } && IsTask(value.Type);

    /// <summary>
    /// Gets whether the value is a task that is completed already, so that awaiting it changes nothing.
    /// </summary>
    /// <param name="value">The returned value without its conversions.</param>
    /// <returns><see langword="true"/> for <c language="csharp">Task.CompletedTask</c>, <c language="csharp">Task.FromResult(value)</c> and their siblings, a new <c language="csharp">ValueTask&lt;T&gt;</c> of a value, and a choice between such tasks.</returns>
    internal bool IsCompleted(IOperation value)
        => FunctionBody.RemoveConversions(value) switch
        {
            IPropertyReferenceOperation { Property: { } property } => IsTask(property.ContainingType) && string.Equals(property.Name, "CompletedTask", StringComparison.Ordinal),
            IInvocationOperation { TargetMethod: { } method } => IsTask(method.ContainingType) && CompletedFactories.Contains(method.Name),
            IObjectCreationOperation creation => IsCompletedValueTask(creation),
            IConditionalOperation { WhenFalse: { } whenFalse } choice => IsCompleted(choice.WhenTrue) && IsCompleted(whenFalse),
            ISwitchExpressionOperation choice => choice.Arms.All(arm => IsCompleted(arm.Value)),
            _ => false
        };

    /// <summary>
    /// A <c language="csharp">ValueTask</c> of a value is completed. One of a task is not, and one of a source has a second argument.
    /// </summary>
    private bool IsCompletedValueTask(IObjectCreationOperation creation)
        => _valueTasks.Contains(creation.Type?.OriginalDefinition) && creation.Arguments.Length is <= 1 && creation.Arguments.All(argument => !IsTask(argument.Parameter?.Type));

    private static ImmutableHashSet<ISymbol?> Find(Compilation compilation, params string[] names)
        => [.. names.Select(compilation.GetTypeByMetadataName).OfType<ISymbol>()];
}
