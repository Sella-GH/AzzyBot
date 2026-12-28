using System;
using System.Collections.Generic;
using System.Linq;

using AzzyBot.Bot.Commands.General;
using AzzyBot.Bot.Services.Discord;

using DSharpPlus.Commands.Trees;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.Discord;

public sealed class ErrorReportOptionsTests
{
    [Fact]
    public void ASecretOptionIsNamedAsSetAndNeverWithItsValue()
    {
        Command command = CommandBuilder.From<ConfigGroup>().Build().Flatten().Single(static c => string.Equals(c.Name, "modify-azuracast", StringComparison.Ordinal));
        Dictionary<CommandParameter, object?> arguments = command.Parameters.ToDictionary(static p => p, static object? (p) => p.Name switch
        {
            "url" => new Uri("https://radio.example.org/"),
            "instanceAdminGroup" => "Admins",
            _ => null
        });

        IReadOnlyDictionary<string, string> options = ErrorReportOptions.Describe(arguments);

        Assert.Equal("set", options["url"]);
        Assert.Equal("undefined", options["apiKey"]);
        Assert.Equal("Admins", options["instanceAdminGroup"]);
    }

    [Theory]
    [InlineData("apiKey", true)]
    [InlineData("instanceAdminGroup", false)]
    public void OnlyAGivenSecretOptionCountsAsOne(string givenOption, bool expected)
    {
        Command command = CommandBuilder.From<ConfigGroup>().Build().Flatten().Single(static c => string.Equals(c.Name, "modify-azuracast", StringComparison.Ordinal));
        Dictionary<CommandParameter, object?> arguments = command.Parameters.ToDictionary(static p => p, static object? (_) => null);
        arguments[command.Parameters.Single(p => string.Equals(p.Name, givenOption, StringComparison.Ordinal))] = "given";

        bool hasSecret = ErrorReportOptions.HasSecret(arguments);

        Assert.Equal(expected, hasSecret);
    }
}
