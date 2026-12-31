using System.Threading.Tasks;

using Xunit;

namespace CodeRules.Analyzers.Tests;

public sealed class ObjectInitializerArgumentAnalyzerTests
{
    private static async Task RunAsync(string statement, bool isTestProject = false)
    {
        string source = $$"""
            using System;
            using System.Collections.Generic;
            using System.Linq;
            using System.Linq.Expressions;

            internal sealed class Item
            {
                public Item() { }

                public Item(int id) => Id = id;

                public int Id { get; set; }

                public Item? Child { get; set; }

                public List<Item>? Children { get; set; }
            }

            internal sealed class Holder
            {
                public Holder(params Item[] items) { }
            }

            internal class Sample
            {
                private static void Take(Item item) { }

                private static Item Create(Item item) => item;

                private static void TakeMany(params Item[] items) { }

                private static void TakeGeneric<T>(T value) { }

                private void Run(List<Item> items, Dictionary<string, Item> map, Item existing)
                {
            {{statement}}
                }
            }
            """;

        await AnalyzerRunner.VerifyAsync<ObjectInitializerArgumentAnalyzer>(source, isTestProject);
    }

    private static async Task RunDeclarationAsync(string declaration)
        => await AnalyzerRunner.VerifyAsync<ObjectInitializerArgumentAnalyzer>($$"""
            internal sealed class Opt { public int X { get; set; } }

            internal class B
            {
                public B() { }

                public B(Opt opt) { }
            }

            {{declaration}}
            """);

    [Fact]
    public async Task ReportsTheCreationOfATypeParameterAsync()
        => await RunDeclarationAsync("""
            internal interface IOpt { int X { get; set; } }

            internal static class Creator
            {
                private static void Take(IOpt opt) { }

                private static void Run<T>()
                    where T : class, IOpt, new()
                {
                    Take({|RUL0004:new T { X = 1 }|});
                }
            }
            """);

    [Theory]
    [InlineData("TakeMany({|RUL0004:new Item { Id = 1 }|}, {|RUL0004:new Item { Id = 2 }|});")]
    [InlineData("items?.Add({|RUL0004:new Item { Id = 1 }|});")]
    [InlineData("GC.KeepAlive({|RUL0004:new Item { Id = 1 }|});")]
    [InlineData("while (Create({|RUL0004:new Item { Id = 1 }|}) == existing) { }")]
    [InlineData("if (Create({|RUL0004:new Item { Id = 1 }|}) == existing) return;")]
    [InlineData("try { } catch (Exception) when (Create({|RUL0004:new Item { Id = 1 }|}) == existing) { }")]
    [InlineData("_ = from item in items select Create({|RUL0004:new Item { Id = 1 }|});")]
    [InlineData("dynamic receiver = items; receiver.Add({|RUL0004:new Item { Id = 1 }|});")]
    [InlineData("dynamic value = existing; Holder holder = new(value, {|RUL0004:new Item { Id = 1 }|});")]
    [InlineData("dynamic receiver = map; _ = receiver[{|RUL0004:new Item { Id = 1 }|}];")]
    [InlineData("dynamic id = 1; items.Add({|RUL0004:new Item(id) { Child = null }|});")]
    public async Task ReportsAnObjectInitialiserAsAnArgumentAsync(string statement)
        => await RunAsync(statement);

    [Fact]
    public async Task ReportsAnObjectInitialiserElementInAMemberOfAnObjectInitialiserAsync()
        => await RunAsync("Item item = new() { Child = new Item() { Children = [{|RUL0004:new Item() { Id = 1 }|}] } };");

    [Theory]
    [InlineData("TakeGeneric(new List<Item> { existing });")]
    [InlineData("Take(new Item { });")]
    [InlineData("TakeMany(new[] { new Item { Id = 1 } });")]
    public async Task DoesNotReportOtherShapesAsync(string statement)
        => await RunAsync(statement);

    [Fact]
    public async Task DoesNotReportInsideAnExpressionTreeAsync()
        => await RunAsync("Expression<Func<Item>> expression = () => Create(new Item { Id = 1 });");

    [Theory]
    [InlineData("class E : B { public E() : base(new Opt { X = 1 }) { } }")]
    [InlineData("class E() : B(new Opt { X = 2 });")]
    [InlineData("class E { private readonly B _b = M(new Opt { X = 1 }); static B M(Opt opt) => new(opt); }")]
    [InlineData("class E { public B P { get; } = M(new Opt { X = 1 }); static B M(Opt opt) => new(opt); }")]
    [InlineData("class E { event System.Action Changed = M(new Opt { X = 1 }); static System.Action M(Opt opt) => () => { }; }")]
    public async Task DoesNotReportWhereNoLocalCanBeDeclaredAsync(string declaration)
        => await RunDeclarationAsync(declaration);

    [Theory]
    [InlineData("class E { B P => new({|RUL0004:new Opt { X = 1 }|}); }")]
    [InlineData("class E { System.Func<B> F = () => new({|RUL0004:new Opt { X = 1 }|}); }")]
    [InlineData("class E { B P { get { return new({|RUL0004:new Opt { X = 1 }|}); } } }")]
    public async Task ReportsWhereALocalCanBeDeclaredAsync(string declaration)
        => await RunDeclarationAsync(declaration);

    [Fact]
    public async Task ReportsInATestProjectAsync()
        => await RunAsync("Take({|RUL0004:new Item { Id = 1 }|});", isTestProject: true);
}
