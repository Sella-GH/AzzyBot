using AzzyBot.Bot.Settings;
using AzzyBot.Bot.Settings.Validators;

using Xunit;

namespace AzzyBot.Bot.Tests.Settings.Validators;

public sealed class CoreUpdaterValidatorTests
{
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void EitherValueOfTheSwitchesPasses(bool value)
    {
        CoreUpdaterSettings settings = new() { DisplayChangelog = value, DisplayInstructions = value };

        Assert.True(new CoreUpdaterValidator().Validate(name: null, settings).Succeeded);
    }
}
