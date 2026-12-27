using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

/// <summary>
/// RUL0004 also reports an object that a local before the statement would create at another time, and it accepts the split statement.
/// </summary>
public sealed class ObjectInitializerStatementTests
{
    [Theory]
    [InlineData("list?.Add({|RUL0004:new Item { Id = Next() }|});")]
    [InlineData("_ = ok && Take({|RUL0004:new Item { Id = Next() }|});")]
    [InlineData("_ = ok || Take({|RUL0004:new Item { Id = Next() }|});")]
    [InlineData("_ = existing ?? Create({|RUL0004:new Item { Id = Next() }|});")]
    [InlineData("_ = ok ? Take({|RUL0004:new Item { Id = Next() }|}) : ok;")]
    [InlineData("_ = ok switch { true => Take({|RUL0004:new Item { Id = Next() }|}), _ => ok };")]
    public async Task ReportsAnObjectThatIsCreatedOnlySometimesAsync(string statement)
        => await VerifyAsync(statement);

    [Theory]
    [InlineData("while (Take({|RUL0004:new Item { Id = Next() }|})) { }")]
    [InlineData("do { } while (Take({|RUL0004:new Item { Id = Next() }|}));")]
    [InlineData("for (int i = 0; Take({|RUL0004:new Item { Id = i }|}); i++) { }")]
    public async Task ReportsAnObjectThatIsCreatedInEveryRoundAsync(string statement)
        => await VerifyAsync(statement);

    [Theory]
    [InlineData("if (value is int id && Take({|RUL0004:new Item { Id = id }|})) Next();")]
    [InlineData("switch (value) { case int id when Take({|RUL0004:new Item { Id = id }|}): break; }")]
    [InlineData("try { Next(); } catch (Exception e) when (Take({|RUL0004:new Item { Id = e.HResult }|})) { }")]
    [InlineData("_ = from number in numbers select Create({|RUL0004:new Item { Id = number }|});")]
    public async Task ReportsAnObjectFromAValueInsideTheStatementAsync(string statement)
        => await VerifyAsync(statement);

    [Theory]
    [InlineData("if (list is not null) { Item item = new() { Id = Next() }; list.Add(item); }")]
    [InlineData("while (true) { Item item = new() { Id = Next() }; if (!Take(item)) break; }")]
    [InlineData("if (value is int id) { Item item = new() { Id = id }; if (Take(item)) Next(); }")]
    [InlineData("_ = from number in numbers let item = new Item { Id = number } select Create(item);")]
    public async Task DoesNotReportTheSplitStatementAsync(string statement)
        => await VerifyAsync(statement);

    private static async Task VerifyAsync(string statement)
        => await AnalyzerRunner.VerifyAsync<ObjectInitializerArgumentAnalyzer>($$"""
            using System;
            using System.Collections.Generic;
            using System.Linq;

            internal sealed class Item
            {
                public int Id { get; set; }
            }

            internal static class Sample
            {
                private static int _count;

                private static int Next()
                    => ++_count;

                private static bool Take(Item item)
                    => item.Id < 3;

                private static Item Create(Item item)
                    => item;

                private static void Run(List<Item>? list, Item? existing, bool ok, object value, int[] numbers)
                {
                    {{statement}}
                }
            }
            """);
}
