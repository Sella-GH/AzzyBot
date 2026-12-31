using System.Net;

using AzzyBot.Core.Utilities.General;

using Xunit;

namespace AzzyBot.Core.Tests.Utilities.General;

public sealed class PublicAddressTests
{
    [Theory]
    [InlineData("2606:4700:4700::1111", true)]
    [InlineData("127.0.0.1", false)]
    [InlineData("0.0.0.0", false)]
    [InlineData("172.31.255.255", false)]
    [InlineData("172.32.0.1", true)]
    [InlineData("169.254.169.254", false)]
    [InlineData("100.64.0.1", false)]
    [InlineData("100.128.0.1", true)]
    [InlineData("fd00::1", false)]
    [InlineData("192.0.0.1", false)]
    [InlineData("192.0.2.1", false)]
    [InlineData("192.88.99.1", false)]
    [InlineData("198.19.255.255", false)]
    [InlineData("198.51.100.1", false)]
    [InlineData("203.0.113.1", false)]
    [InlineData("224.0.0.1", false)]
    [InlineData("255.255.255.255", false)]
    [InlineData("168.63.129.16", false)]
    [InlineData("2001::1", false)]
    [InlineData("2001:db8::1", false)]
    [InlineData("3fff::1", false)]
    [InlineData("::ffff:93.184.215.14", true)]
    [InlineData("::ffff:192.168.1.10", false)]
    [InlineData("64:ff9b::93.184.215.14", true)]
    [InlineData("64:ff9b::10.0.0.1", false)]
    [InlineData("2002:5db8:d70e::1", true)]
    [InlineData("2002:a00:1::1", false)]
    public void OnlyAnAddressOfThePublicInternetIsPublic(string address, bool expected)
        => Assert.Equal(expected, PublicAddress.IsPublic(IPAddress.Parse(address)));
}
