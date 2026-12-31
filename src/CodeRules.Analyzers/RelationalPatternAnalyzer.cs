using System;
using System.Collections.Generic;
using System.Collections.Immutable;
using System.Globalization;
using System.Linq;
using System.Threading;

using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Diagnostics;
using Microsoft.CodeAnalysis.Operations;

namespace CodeRules.Analyzers;

/// <summary>
/// RUL0002: reports a chain of comparisons of one value with constants that a relational or <see langword="or"/> pattern says shorter,
/// such as <c language="csharp">x &gt;= 0 &amp;&amp; x &lt;= 10</c>, <c language="csharp">x &lt; 0 || x &gt; 10</c>, <c language="csharp">x == A || x == B</c> and <c language="csharp">x != A &amp;&amp; x != B</c>,
/// and a single relational comparison of a value with a constant, such as <c language="csharp">x &lt; 0</c>, which is written <c language="csharp">x is &lt; 0</c>.
/// </summary>
/// <remarks>
/// Both cases are skipped when a user-defined operator does the comparison, and when the pattern would not compile or would mean something else (a <c language="csharp">NaN</c> constant, a constant that the type of the value does not take, a comparison of references).
/// The single comparison is also skipped when it is an operand of a chain that the first case reports, when the value is nullable, when the comparison converts the value and the constant has another type than the value, and when no value or every value of the type passes it.
/// Both cases are skipped inside an expression tree, which has no patterns.
/// </remarks>
[DiagnosticAnalyzer(LanguageNames.CSharp)]
internal sealed class RelationalPatternAnalyzer : DiagnosticAnalyzer
{
    private static readonly DiagnosticDescriptor Rule = new
    (
        DiagnosticIds.RelationalPattern,
        "Relational pattern",
        "Write the comparisons of '{0}' as a pattern, such as 'is < 0', 'is >= 0 and <= 10' or 'is A or B'",
        DiagnosticIds.Category,
        DiagnosticSeverity.Warning,
        isEnabledByDefault: true,
        description: "A pattern names the compared value once, where a comparison chain repeats it."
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

        context.RegisterSyntaxNodeAction(nodeContext => Analyze(in nodeContext, expressionType), SyntaxKind.LogicalAndExpression, SyntaxKind.LogicalOrExpression);
        context.RegisterOperationAction(operationContext => AnalyzeSingle(in operationContext, expressionType), OperationKind.Binary);
    }

    private static void Analyze(in SyntaxNodeAnalysisContext context, INamedTypeSymbol? expressionType)
    {
        // Only the outermost node of a chain of the same operator is analysed, with all its operands.
        if (context.Node is not BinaryExpressionSyntax chain || (chain.Parent is BinaryExpressionSyntax parent && parent.IsKind(chain.Kind())))
            return;

        if (context.SemanticModel.GetOperation(chain, context.CancellationToken) is { } operation && ExpressionTrees.IsInExpressionTree(operation, expressionType))
            return;

        foreach (string subject in GetCandidates(chain, context.SemanticModel, context.CancellationToken).Take(1))
        {
            context.ReportDiagnostic(Diagnostic.Create(Rule, chain.GetLocation(), subject));
        }
    }

    /// <summary>
    /// Gets the values of a chain that a pattern can name.
    /// A pattern makes its comparisons at once, so an operand that calls or writes something separates the comparisons before it from the ones after it.
    /// Joined over it, they could read an old value or decide anew whether the operand runs.
    /// </summary>
    private static List<string> GetCandidates(BinaryExpressionSyntax chain, SemanticModel model, CancellationToken cancellationToken)
    {
        SyntaxKind chainKind = chain.Kind();
        List<string> candidates = [];
        Dictionary<string, SubjectComparisons> subjects = [with(StringComparer.Ordinal)];
        foreach (ExpressionSyntax operand in GetOperands(chain, chainKind))
        {
            if (operand.DescendantNodesAndSelf().Any(node => IsCallOrWrite(node, model, cancellationToken)))
            {
                subjects.Clear();
                continue;
            }

            if (!TryGetComparison(operand, model, cancellationToken, out ExpressionSyntax? subject, out SyntaxKind comparison) || !IsStable(subject))
                continue;

            string key = subject.ToString();
            subjects.TryGetValue(key, out SubjectComparisons comparisons);
            comparisons = comparisons.Add(comparison);
            subjects[key] = comparisons;
            if (comparisons.IsPatternCandidate(chainKind) && !candidates.Contains(key))
                candidates.Add(key);
        }

        return candidates;
    }

    private static void AnalyzeSingle(in OperationAnalysisContext context, INamedTypeSymbol? expressionType)
    {
        if (context.Operation is not IBinaryOperation operation
            || operation.OperatorKind is not (BinaryOperatorKind.LessThan or BinaryOperatorKind.LessThanOrEqual or BinaryOperatorKind.GreaterThan or BinaryOperatorKind.GreaterThanOrEqual)
            || operation.OperatorMethod is not null
            || operation.IsLifted
            || operation.Syntax is not BinaryExpressionSyntax syntax)
        {
            return;
        }

        IOperation constant = (operation.RightOperand.ConstantValue.HasValue)
            ? operation.RightOperand
            : operation.LeftOperand;

        bool constantIsRight = ReferenceEquals(constant, operation.RightOperand);
        IOperation value = (constantIsRight) ? operation.LeftOperand : operation.RightOperand;

        if (!constant.ConstantValue.HasValue
            || value.ConstantValue.HasValue
            || !IsPatternEquivalent(value, constant)
            || MatchesNoOrEveryValue(operation, value, constant.ConstantValue.Value)
            || ExpressionTrees.IsInExpressionTree(operation, expressionType))
        {
            return;
        }

        ExpressionSyntax subject = (constantIsRight) ? syntax.Left : syntax.Right;

        // A chain that names this value reports its comparisons together.
        if (IsStable(subject) && FindChain(syntax) is { } chain && GetCandidates(chain, context.Operation.SemanticModel!, context.CancellationToken).Contains(subject.ToString(), StringComparer.Ordinal))
            return;

        context.ReportDiagnostic(Diagnostic.Create(Rule, syntax.GetLocation(), subject.ToString()));
    }

    /// <summary>
    /// Gets the outermost node of the chain of one <c language="csharp">&amp;&amp;</c> or <c language="csharp">||</c> operator that the comparison is an operand of.
    /// </summary>
    private static BinaryExpressionSyntax? FindChain(BinaryExpressionSyntax comparison)
    {
        SyntaxNode current = comparison;
        while (current.Parent is ParenthesizedExpressionSyntax parenthesized)
        {
            current = parenthesized;
        }

        if (current.Parent is not BinaryExpressionSyntax chain || chain.Kind() is not (SyntaxKind.LogicalAndExpression or SyntaxKind.LogicalOrExpression))
            return null;

        while (chain.Parent is BinaryExpressionSyntax parent && parent.IsKind(chain.Kind()))
        {
            chain = parent;
        }

        return chain;
    }

    /// <summary>
    /// Whether no value of the type passes the comparison, such as <c language="csharp">u &lt; 0</c> for a <see cref="uint"/>, because the compiler rejects its pattern (CS8518), or every value does, such as <c language="csharp">u &gt;= 0</c>, because the compiler warns about its pattern (CS8794).
    /// </summary>
    private static bool MatchesNoOrEveryValue(IBinaryOperation operation, IOperation value, object? constant)
    {
        bool isStrict = operation.OperatorKind is BinaryOperatorKind.LessThan or BinaryOperatorKind.GreaterThan;
        bool isBelow = (operation.OperatorKind is BinaryOperatorKind.LessThan or BinaryOperatorKind.LessThanOrEqual) == ReferenceEquals(value, operation.LeftOperand);
        if (constant is double or float)
        {
            double number = Convert.ToDouble(constant, CultureInfo.InvariantCulture);

            // NaN passes no comparison, so a comparison with an infinity never holds for every value.
            bool isInfinity = (isBelow) ? double.IsNegativeInfinity(number) : double.IsPositiveInfinity(number);

            return isStrict && isInfinity;
        }

        ITypeSymbol? type = (value is IConversionOperation { IsImplicit: true } conversion)
            ? conversion.Operand.Type
            : value.Type;

        SpecialType special = (type is INamedTypeSymbol { EnumUnderlyingType: { } underlying })
            ? underlying.SpecialType
            : type?.SpecialType ?? SpecialType.None;

        // The limits of a native integer depend on the platform, except the smallest value of an unsigned one.
#pragma warning disable IDE0072 // Only the numbers have limits, and the other special types take the discard arm (2026-12-24).
        (decimal Smallest, decimal Largest)? limits = special switch
        {
            SpecialType.System_SByte => (sbyte.MinValue, sbyte.MaxValue),
            SpecialType.System_Byte => (byte.MinValue, byte.MaxValue),
            SpecialType.System_Int16 => (short.MinValue, short.MaxValue),
            SpecialType.System_UInt16 or SpecialType.System_Char => (ushort.MinValue, ushort.MaxValue),
            SpecialType.System_Int32 => (int.MinValue, int.MaxValue),
            SpecialType.System_UInt32 => (uint.MinValue, uint.MaxValue),
            SpecialType.System_Int64 => (long.MinValue, long.MaxValue),
            SpecialType.System_UInt64 => (ulong.MinValue, ulong.MaxValue),
            SpecialType.System_Decimal => (decimal.MinValue, decimal.MaxValue),
            SpecialType.System_UIntPtr => (0, decimal.MaxValue),
            _ => null
        };
#pragma warning restore IDE0072

        if (limits is not { } range)
            return false;

        decimal limit = (isBelow == isStrict) ? range.Smallest : range.Largest;

        return Convert.ToDecimal(constant, CultureInfo.InvariantCulture) == limit;
    }

    /// <summary>
    /// Whether the pattern compiles and means the same: the value keeps its own type and the constant is no <c language="csharp">NaN</c>.
    /// The one implicit conversion that is reported is the promotion of a small integer or a char to <see cref="int"/> when the constant has the very same type (<c language="csharp">c &gt;= 'a'</c>).
    /// Any other is left alone, also where a pattern could express it, such as <c language="csharp">b &lt; 5</c> for a <see cref="byte"/>.
    /// </summary>
    private static bool IsPatternEquivalent(IOperation value, IOperation constant)
    {
        if (constant.ConstantValue.Value is double.NaN or float.NaN)
            return false;

        ITypeSymbol? type = value.Type;
        if (value is IConversionOperation { IsImplicit: true } conversion)
        {
            type = conversion.Operand.Type;
            ITypeSymbol? constantType = (constant is IConversionOperation { IsImplicit: true } constantConversion)
                ? constantConversion.Operand.Type
                : constant.Type;

            if (type is null || !IsSmallIntegerOrChar(type) || !SymbolEqualityComparer.Default.Equals(type, constantType))
                return false;
        }

        return type is not null
            && (type.TypeKind is TypeKind.Enum
                || IsSmallIntegerOrChar(type)
                || type.SpecialType is SpecialType.System_Int32 or SpecialType.System_UInt32 or SpecialType.System_Int64 or SpecialType.System_UInt64 or SpecialType.System_Single or SpecialType.System_Double or SpecialType.System_Decimal or SpecialType.System_IntPtr or SpecialType.System_UIntPtr);
    }

    private static bool IsSmallIntegerOrChar(ITypeSymbol type)
        => type.SpecialType is SpecialType.System_SByte or SpecialType.System_Byte or SpecialType.System_Int16 or SpecialType.System_UInt16 or SpecialType.System_Char;

    private static bool IsCallOrWrite(SyntaxNode node, SemanticModel model, CancellationToken cancellationToken)
        => node is BaseObjectCreationExpressionSyntax or AssignmentExpressionSyntax or AwaitExpressionSyntax
            // A nameof runs nothing, and it is the only invocation that has a constant value.
            || (node is InvocationExpressionSyntax invocation && !model.GetConstantValue(invocation, cancellationToken).HasValue)
            || node.Kind() is SyntaxKind.PreIncrementExpression or SyntaxKind.PreDecrementExpression or SyntaxKind.PostIncrementExpression or SyntaxKind.PostDecrementExpression;

    private static List<ExpressionSyntax> GetOperands(BinaryExpressionSyntax chain, SyntaxKind chainKind)
    {
        List<ExpressionSyntax> operands = [];
        Collect(chain, chainKind, operands);

        return operands;
    }

    private static void Collect(ExpressionSyntax expression, SyntaxKind chainKind, List<ExpressionSyntax> operands)
    {
        if (expression is BinaryExpressionSyntax binary && binary.IsKind(chainKind))
        {
            Collect(binary.Left, chainKind, operands);
            Collect(binary.Right, chainKind, operands);

            return;
        }

        while (expression is ParenthesizedExpressionSyntax parenthesized)
        {
            expression = parenthesized.Expression;
        }

        operands.Add(expression);
    }

    /// <summary>
    /// Splits <c language="csharp">subject op constant</c> or <c language="csharp">constant op subject</c> into the subject and the operator as read with the subject on the left.
    /// </summary>
    private static bool TryGetComparison(ExpressionSyntax operand, SemanticModel model, CancellationToken cancellationToken, out ExpressionSyntax subject, out SyntaxKind comparison)
    {
        subject = operand;
        comparison = SyntaxKind.None;

        if (operand is not BinaryExpressionSyntax binary)
            return false;

        SyntaxKind kind = binary.Kind();
        if (kind is not (SyntaxKind.EqualsExpression or SyntaxKind.NotEqualsExpression or SyntaxKind.LessThanExpression or SyntaxKind.LessThanOrEqualExpression or SyntaxKind.GreaterThanExpression or SyntaxKind.GreaterThanOrEqualExpression))
            return false;

        bool leftIsConstant = IsConstant(binary.Left, model, cancellationToken);
        bool rightIsConstant = IsConstant(binary.Right, model, cancellationToken);
        if (leftIsConstant == rightIsConstant)
            return false;

        subject = (rightIsConstant) ? binary.Left : binary.Right;
        ExpressionSyntax constant = (rightIsConstant) ? binary.Right : binary.Left;
        if (!HasPatternForm(binary, subject, constant, model, cancellationToken))
            return false;

        comparison = (rightIsConstant) ? kind : Mirror(kind);

        return true;
    }

    /// <summary>
    /// Whether a comparison of a chain compiles as a pattern and means the same.
    /// A string is the only reference type whose comparison with a constant compares the values, as the pattern does.
    /// </summary>
    private static bool HasPatternForm(BinaryExpressionSyntax comparison, ExpressionSyntax subject, ExpressionSyntax constant, SemanticModel model, CancellationToken cancellationToken)
    {
        if (model.GetConstantValue(constant, cancellationToken).Value is double.NaN or float.NaN)
            return false;

        ITypeSymbol? type = model.GetTypeInfo(subject, cancellationToken).Type;
        bool isString = type?.SpecialType is SpecialType.System_String;
        return type is not null
            && (isString || !type.IsReferenceType)
            && model.ClassifyConversion(constant, type) is { IsImplicit: true, IsUserDefined: false }
            && (isString || model.GetOperation(comparison, cancellationToken) is not IBinaryOperation { OperatorMethod: not null });
    }

    private static SyntaxKind Mirror(SyntaxKind kind)
#pragma warning disable IDE0072 // The kinds of syntax are hundreds, and only a comparison is mirrored (2026-12-24).
        => kind switch
        {
            SyntaxKind.LessThanExpression => SyntaxKind.GreaterThanExpression,
            SyntaxKind.LessThanOrEqualExpression => SyntaxKind.GreaterThanOrEqualExpression,
            SyntaxKind.GreaterThanExpression => SyntaxKind.LessThanExpression,
            SyntaxKind.GreaterThanOrEqualExpression => SyntaxKind.LessThanOrEqualExpression,
            _ => kind
        };
#pragma warning restore IDE0072

    /// <summary>
    /// A constant that a pattern can hold, other than <see langword="null"/>, which is compared by <c language="csharp">is null</c> and not part of this rule.
    /// </summary>
    private static bool IsConstant(ExpressionSyntax expression, SemanticModel model, CancellationToken cancellationToken)
    {
        Optional<object?> value = model.GetConstantValue(expression, cancellationToken);

        return value.HasValue && value.Value is not null;
    }

    /// <summary>
    /// Whether the subject reads the same each time, so naming it once in a pattern changes nothing: names, member accesses and <see langword="this"/>.
    /// </summary>
    private static bool IsStable(ExpressionSyntax subject)
        => subject switch
        {
            IdentifierNameSyntax or ThisExpressionSyntax => true,
            MemberAccessExpressionSyntax member => IsStable(member.Expression),
            ParenthesizedExpressionSyntax parenthesized => IsStable(parenthesized.Expression),
            _ => false
        };
}
