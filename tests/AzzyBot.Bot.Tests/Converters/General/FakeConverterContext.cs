using System.Diagnostics.CodeAnalysis;

using DSharpPlus.Commands.Converters;

namespace AzzyBot.Bot.Tests.Converters.General;

/// <summary>
/// A context that holds only the argument of a command, the one thing that a converter of a text reads.
/// </summary>
public sealed record class FakeConverterContext : ConverterContext
{
    [SetsRequiredMembers]
    [SuppressMessage("Design", "MA0191:Do not use the null-forgiving operator", Justification = "Each of these members needs a connection to Discord, and no converter of a text reads one (2026-12-27).")]
    public FakeConverterContext(object? argument)
    {
        User = null!;
        Channel = null!;
        Extension = null!;
        Command = null!;
        ServiceScope = null!;
        Argument = argument;
    }

    public override bool NextArgument()
        => false;
}
