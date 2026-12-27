using System;
using System.Security.Cryptography;
using System.Text;

using AzzyBot.Core.Services.General;

using Xunit;

namespace AzzyBot.Core.Tests.Services.General;

[Collection(nameof(CryptoStoredKeyGroup))]
public sealed class CryptoStoredKeyTests : IDisposable
{
    private static readonly byte[] Key = Encoding.ASCII.GetBytes("0123456789abcdef0123456789abcdef");
    private static readonly byte[] OtherKey = Encoding.ASCII.GetBytes("fedcba9876543210fedcba9876543210");

    public CryptoStoredKeyTests()
        => Crypto.SetEncryptionKey(Key);

    public void Dispose()
        => Crypto.SetEncryptionKey(new byte[32]);

    [Fact]
    public void TheOverloadsWithoutAKeyUseTheStoredKey()
    {
        string cipher = Crypto.Encrypt("secret");

        Assert.Equal("secret", Crypto.Decrypt(cipher));
        Assert.Equal("secret", Crypto.Decrypt(cipher, Key));
    }

    [Fact]
    public void AReplacedStoredKeyCannotReadOlderCiphers()
    {
        string cipher = Crypto.Encrypt("secret");

        Crypto.SetEncryptionKey(OtherKey);

        Assert.Throws<AuthenticationTagMismatchException>(() => Crypto.Decrypt(cipher));
    }

    [Theory]
    [InlineData(0)]
    [InlineData(31)]
    [InlineData(33)]
    public void AKeyOfTheWrongLengthIsRefusedAndTheOldKeyStays(int length)
    {
        string cipher = Crypto.Encrypt("secret");
        byte[] key = new byte[length];

        Assert.Throws<ArgumentOutOfRangeException>(() => Crypto.SetEncryptionKey(key));
        Assert.Equal("secret", Crypto.Decrypt(cipher));
    }
}
