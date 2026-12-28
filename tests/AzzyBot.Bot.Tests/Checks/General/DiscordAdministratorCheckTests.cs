using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Constants;

using DSharpPlus.Entities;

using Xunit;

namespace AzzyBot.Bot.Tests.Checks.General;

public sealed class DiscordAdministratorCheckTests
{
    [Theory]
    [InlineData(DiscordPermission.Administrator, null)]
    [InlineData(DiscordPermission.ManageGuild, GeneralTextConstants.AdministratorRequired)]
    public void OnlyAnAdministratorPasses(DiscordPermission permission, string? expected)
    {
        DiscordPermissions permissions = DiscordPermissions.None + permission;

        string? refusal = DiscordAdministratorCheck.FindRefusal(permissions);

        Assert.Equal(expected, refusal);
    }
}
