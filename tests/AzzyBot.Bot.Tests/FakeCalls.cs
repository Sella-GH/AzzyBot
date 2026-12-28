using System;
using System.Collections.Generic;
using System.Reflection;

namespace AzzyBot.Bot.Tests;

/// <summary>
/// Stands in for an interface: it answers the members that a test names and keeps the order of the calls.
/// Every other member fails the test.
/// </summary>
public class FakeCalls : DispatchProxy
{
    private readonly Dictionary<string, Func<object?[], object?>> _answers = [with(StringComparer.Ordinal)];
    private readonly List<string> _calls = [];

    public IReadOnlyList<string> Calls
        => _calls;

    public void Answer(string member, Func<object?[], object?> answer)
        => _answers[member] = answer;

    protected override object? Invoke(MethodInfo? targetMethod, object?[]? args)
    {
        string member = targetMethod?.Name ?? string.Empty;
        _calls.Add(member);

        return (_answers.TryGetValue(member, out Func<object?[], object?>? answer))
            ? answer(args ?? [])
            : throw new NotSupportedException(member);
    }
}
