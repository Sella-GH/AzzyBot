using System.Collections.Immutable;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0004: reports an object creation with an object initialiser that is passed as an argument, added through a collection initialiser or written as an element of a collection expression.
/// The object is bound to a named local first.
/// Where a local before the statement would not compile or would change what the code does, the statement is split, so that the local stands where the object is created.
/// </summary>
/// <remarks>
/// Skipped: an initialiser without members, an expression tree and the places outside a statement: a constructor initialiser, the base arguments of a primary constructor and the initialiser of a field, an event or a property.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class ObjectInitializerArgumentAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.ObjectInitializerArgument,
        "Object initialiser argument",
        "Bind the new '{0}' to a named local, or split the statement, for example with an 'if', where a local before it would not compile or would change what the code does",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "An object creation with an object initialiser is not nested in a call, a constructor call, a collection initialiser or a collection expression. Expression trees are exempt."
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
        INamedTypeSymbol? expressionType = ExpressionTrees.GetExpressionType(context.Compilation);

        // A constructor with a dynamic argument is bound at run time and is a dynamic object creation, not an object creation.
        context.RegisterOperationAction(operationContext => AnalyzeCreation(in operationContext, expressionType), OperationKind.ObjectCreation, OperationKind.DynamicObjectCreation, OperationKind.TypeParameterObjectCreation);
    }

    private static void AnalyzeCreation(in OperationAnalysisContext context, INamedTypeSymbol? expressionType)
    {
        IOperation creation = context.Operation;
        if (creation.IsImplicit
            || creation.Syntax is not BaseObjectCreationExpressionSyntax { Initializer: { Expressions.Count: > 0 } initializer } syntax
            || !initializer.IsKind(SyntaxKind.ObjectInitializerExpression)
            || !IsArgumentOrElement(creation)
            || !CanDeclareLocal(syntax)
            || ExpressionTrees.IsInExpressionTree(creation, expressionType))
        {
            return;
        }

        context.ReportDiagnostic(Diagnostic.Create(Rule, syntax.GetLocation(), creation.Type?.Name));
    }

    private static bool CanDeclareLocal(SyntaxNode creation)
    {
        foreach (SyntaxNode ancestor in creation.Ancestors())
        {
            switch (ancestor)
            {
                case ConstructorInitializerSyntax or PrimaryConstructorBaseTypeSyntax or BaseFieldDeclarationSyntax or PropertyDeclarationSyntax:
                    return false;

                case StatementSyntax or AnonymousFunctionExpressionSyntax or ArrowExpressionClauseSyntax:
                    return true;

                default:
                    break;
            }
        }

        return true;
    }

    private static bool IsArgumentOrElement(IOperation creation)
    {
        IOperation child = creation;
        for (IOperation? parent = creation.Parent; parent is not null; child = parent, parent = parent.Parent)
        {
            switch (parent)
            {
                case IArgumentOperation or ICollectionExpressionOperation:
                    return true;

                // A dynamically bound call holds its arguments directly, next to its receiver.
                case IDynamicInvocationOperation dynamicCall:
                    return dynamicCall.Arguments.Contains(child);

                case IDynamicObjectCreationOperation dynamicCreation:
                    return dynamicCreation.Arguments.Contains(child);

                case IDynamicIndexerAccessOperation dynamicIndexer:
                    return dynamicIndexer.Arguments.Contains(child);

                case IConversionOperation or IParenthesizedOperation:
                    continue;

                // A params array that the compiler builds from the arguments.
                case IArrayInitializerOperation { Parent: IArrayCreationOperation { IsImplicit: true, Parent: IArgumentOperation } }:
                    return true;

                default:
                    return false;
            }
        }

        return false;
    }
}
