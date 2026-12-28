using System;
using System.Collections.Generic;
using System.Linq;

using AzzyBot.Bot.Commands.General;

using DSharpPlus.Commands.Trees;

using Xunit;

namespace AzzyBot.Bot.Tests.Commands;

public sealed class CommandOptionTests
{
    private static readonly string[] NamesOfSecrets = ["key", "token", "password", "secret"];

    /// <summary>
    /// A url of the config commands is the address of an instance, which no report names either.
    /// </summary>
    private static bool IsNamedLikeASecret(CommandParameter parameter)
    {
        bool isAddressOfAnInstance = parameter.Parent.FullName.StartsWith("config ", StringComparison.Ordinal) && parameter.Name.Contains("url", StringComparison.OrdinalIgnoreCase);

        return isAddressOfAnInstance || NamesOfSecrets.Any(n => parameter.Name.Contains(n, StringComparison.OrdinalIgnoreCase));
    }

    [Fact]
    public void EveryOptionNamedLikeASecretIsMarkedAsOne()
    {
        IReadOnlyList<CommandParameter> parameters = [.. CommandTree.ReadCommands().SelectMany(static c => c.Parameters).Where(IsNamedLikeASecret)];

        IEnumerable<string> unmarked = parameters
            .Where(static p => !p.Attributes.OfType<SecretOptionAttribute>().Any())
            .Select(static p => $"{p.Parent.FullName} {p.Name}");

        Assert.NotEmpty(parameters);
        Assert.Empty(unmarked);
    }
}
