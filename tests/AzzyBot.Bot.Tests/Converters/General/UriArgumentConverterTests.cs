using System;
using System.Threading.Tasks;

using AzzyBot.Bot.Converters.General;

using DSharpPlus.Entities;

using Xunit;

namespace AzzyBot.Bot.Tests.Converters.General;

public sealed class UriArgumentConverterTests
{
    private readonly UriArgumentConverter _converter = new();

    private async Task<Optional<Uri>> ConvertAsync(string argument)
    {
        FakeConverterContext stubContext = new(argument);

        return await _converter.ConvertAsync(stubContext);
    }

    [Theory]
    [InlineData("example.com:8080/radio", "https://example.com:8080/radio")]
    [InlineData("example.com:8000", "https://example.com:8000/")]
    [InlineData("example.com/?next=http://other", "https://example.com/?next=http://other")]
    [InlineData("http://example.com/radio", "http://example.com/radio")]
    [InlineData("HTTPS://EXAMPLE.COM", "https://example.com/")]
    public async Task AnAddressBecomesAnAbsoluteWebAddressAsync(string argument, string expected)
    {
        Optional<Uri> result = await ConvertAsync(argument);

        Assert.True(result.HasValue);
        Assert.Equal(expected, result.Value.AbsoluteUri);
    }

    [Theory]
    [InlineData("   ")]
    [InlineData("ftp://example.com/radio")]
    [InlineData("mailto:someone@example.com")]
    public async Task AnArgumentThatIsNoWebAddressGivesNoValueAsync(string argument)
    {
        Optional<Uri> result = await ConvertAsync(argument);

        Assert.False(result.HasValue);
    }
}
