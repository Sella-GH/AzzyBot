using System;
using System.Security.Cryptography;
using System.Text;

using AzzyBot.Core.Services.General;

using Xunit;

namespace AzzyBot.Core.Tests.Services.General;

public sealed class CryptoTests
{
    private static readonly byte[] Key = Encoding.ASCII.GetBytes("0123456789abcdef0123456789abcdef");
    private static readonly byte[] OtherKey = Encoding.ASCII.GetBytes("fedcba9876543210fedcba9876543210");

    [Theory]
    [InlineData("plain text")]
    [InlineData("Grüße 日本語 🎵")]
    public void EncryptThenDecryptReturnsTheOriginalText(string plain)
    {
        string cipher = Crypto.Encrypt(plain, Key);

        Assert.Equal(plain, Crypto.Decrypt(cipher, Key));
    }

    [Fact]
    public void EncryptReturnsNonceCipherAndTagAsBase64()
    {
        string[] parts = Crypto.Encrypt("secret", Key).Split(':');

        Assert.Equal(3, parts.Length);
        Assert.Equal(12, Convert.FromBase64String(parts[0]).Length);
        Assert.Equal(Encoding.UTF8.GetByteCount("secret"), Convert.FromBase64String(parts[1]).Length);
        Assert.Equal(16, Convert.FromBase64String(parts[2]).Length);
    }

    [Fact]
    public void EncryptingTheSameTextTwiceGivesDifferentCiphers()
        => Assert.NotEqual(Crypto.Encrypt("secret", Key), Crypto.Encrypt("secret", Key), StringComparer.Ordinal);

    [Fact]
    public void DecryptWithAnotherKeyThrows()
    {
        string cipher = Crypto.Encrypt("secret", Key);

        Assert.Throws<AuthenticationTagMismatchException>(() => Crypto.Decrypt(cipher, OtherKey));
    }

    [Theory]
    [InlineData(0)]
    [InlineData(1)]
    [InlineData(2)]
    public void DecryptWithATamperedPartThrows(int partIndex)
    {
        string[] parts = Crypto.Encrypt("secret", Key).Split(':');
        byte[] bytes = Convert.FromBase64String(parts[partIndex]);
        bytes[0] ^= 0xFF;
        parts[partIndex] = Convert.ToBase64String(bytes);
        string tampered = string.Join(':', parts);

        Assert.Throws<AuthenticationTagMismatchException>(() => Crypto.Decrypt(tampered, Key));
    }

    [Theory]
    [InlineData("onlyonepart")]
    [InlineData("one:two")]
    [InlineData("one:two:three:four")]
    [InlineData("!!!:!!!:!!!")]
    public void DecryptWithAMalformedCipherThrowsAFormatException(string cipher)
        => Assert.Throws<FormatException>(() => Crypto.Decrypt(cipher, Key));

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    public void EncryptWithoutATextThrows(string plain)
        => Assert.ThrowsAny<ArgumentException>(() => Crypto.Encrypt(plain, Key));

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    public void DecryptWithoutACipherThrows(string cipher)
        => Assert.ThrowsAny<ArgumentException>(() => Crypto.Decrypt(cipher, Key));

    [Theory]
    [InlineData(0)]
    [InlineData(31)]
    [InlineData(33)]
    public void EncryptWithAKeyOfTheWrongLengthThrows(int length)
    {
        byte[] key = new byte[length];

        Assert.Throws<ArgumentOutOfRangeException>(() => Crypto.Encrypt("secret", key));
    }

    [Theory]
    [InlineData(0)]
    [InlineData(31)]
    [InlineData(33)]
    public void DecryptWithAKeyOfTheWrongLengthThrows(int length)
    {
        string cipher = Crypto.Encrypt("secret", Key);
        byte[] key = new byte[length];

        Assert.Throws<ArgumentOutOfRangeException>(() => Crypto.Decrypt(cipher, key));
    }
}
