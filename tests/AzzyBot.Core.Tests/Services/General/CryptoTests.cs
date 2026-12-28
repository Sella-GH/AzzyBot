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

    [Fact]
    public void EncryptThenDecryptReturnsTheOriginalText()
    {
        const string Plain = "Grüße 日本語 🎵";

        string cipher = Crypto.Encrypt(Plain, Key);

        Assert.Equal(Plain, Crypto.Decrypt(cipher, Key));
    }

    [Fact]
    public void AStoredCipherStaysReadable()
        => Assert.Equal("secret", Crypto.Decrypt("bSsYQ3QrJ4TWtB9m:+l1rJxmj:u9xjZjkakPlvzMYyips6AA==", Key));

    [Fact]
    public void EncryptingTheSameTextTwiceGivesDifferentCiphers()
        => Assert.NotEqual(Crypto.Encrypt("secret", Key), Crypto.Encrypt("secret", Key), StringComparer.Ordinal);

    [Fact]
    public void DecryptWithAnotherKeyThrows()
    {
        string cipher = Crypto.Encrypt("secret", Key);

        Assert.Throws<AuthenticationTagMismatchException>(() => Crypto.Decrypt(cipher, OtherKey));
    }

    [Fact]
    public void DecryptRefusesBytesThatAreNoText()
    {
        byte[] nonce = new byte[12];
        byte[] cipherBytes = new byte[1];
        byte[] tag = new byte[16];
        byte[] noText = [0xFF];
        using (AesGcm aes = new(Key, 16))
        {
            aes.Encrypt(nonce, noText, cipherBytes, tag);
        }

        string cipher = $"{Convert.ToBase64String(nonce)}:{Convert.ToBase64String(cipherBytes)}:{Convert.ToBase64String(tag)}";

        Assert.Throws<DecoderFallbackException>(() => Crypto.Decrypt(cipher, Key));
    }

    [Theory]
    [InlineData("AAAA:AAAA")]
    [InlineData("AAAA:AAAA:AAAA:AAAA")]
    public void DecryptWithoutExactlyThreePartsThrowsAFormatException(string cipher)
        => Assert.Throws<FormatException>(() => Crypto.Decrypt(cipher, Key));

    [Fact]
    public void EncryptWithoutATextThrows()
        => Assert.Throws<ArgumentException>(static () => Crypto.Encrypt("   ", Key));

    [Fact]
    public void DecryptWithoutACipherThrows()
        => Assert.Throws<ArgumentException>(static () => Crypto.Decrypt("   ", Key));

    [Fact]
    public void AShorterKeyThatTheAlgorithmAllowsIsRefused()
    {
        byte[] key = new byte[16];

        Assert.Throws<ArgumentOutOfRangeException>(() => Crypto.Encrypt("secret", key));
        Assert.Throws<ArgumentOutOfRangeException>(() => Crypto.Decrypt("AAAA:AAAA:AAAA", key));
    }
}
