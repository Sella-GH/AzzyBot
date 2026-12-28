using System;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

namespace AzzyBot.Core.Services.General;

public static class Crypto
{
    private static readonly UTF8Encoding StrictUtf8 = new(encoderShouldEmitUTF8Identifier: false, throwOnInvalidBytes: true);

    /// <summary>
    /// Whoever uses the stored key holds this lock until the work with it is done, so a replaced key is cleared only when nobody uses it.
    /// </summary>
    private static readonly Lock KeyLock = new();
    private static byte[] EncryptionKey = new byte[32];

    public static void SetEncryptionKey(ReadOnlySpan<byte> key)
    {
        ArgumentOutOfRangeException.ThrowIfLessThan(key.Length, 32, nameof(key));
        ArgumentOutOfRangeException.ThrowIfGreaterThan(key.Length, 32, nameof(key));

        ReplaceKey([.. key]);
    }

    /// <summary>
    /// Clears the stored key. Afterwards the methods that use it throw until a new one is set.
    /// </summary>
    public static void ClearEncryptionKey()
        => ReplaceKey([]);

    /// <summary>
    /// Encrypts the specified plain text using AES-GCM encryption.
    /// </summary>
    /// <param name="plain">The plain text to encrypt.</param>
    /// <returns>A Base64-encoded string containing the nonce, ciphertext, and authentication tag, separated by colons.</returns>
    public static string Encrypt(string plain)
    {
        lock (KeyLock)
        {
            return Encrypt(plain, EncryptionKey);
        }
    }

    /// <summary>
    /// Encrypts the specified plain text using AES-GCM encryption with the provided key span.
    /// </summary>
    /// <param name="plain">The plain text to encrypt.</param>
    /// <param name="key">The 32-byte encryption key.</param>
    /// <returns>A Base64-encoded string containing the nonce, ciphertext, and authentication tag, separated by colons.</returns>
    /// <exception cref="ArgumentException">Thrown if <paramref name="plain"/> is null, empty, or consists only of white-space characters.</exception>
    /// <exception cref="ArgumentOutOfRangeException">Thrown if <paramref name="key"/> is not a 32-byte span.</exception>
    public static string Encrypt(string plain, ReadOnlySpan<byte> key)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(plain);
        ArgumentOutOfRangeException.ThrowIfNotEqual(key.Length, 32, nameof(key));

        byte[] nonce = new byte[12];
        RandomNumberGenerator.Fill(nonce);

        byte[] plainBytes = Encoding.UTF8.GetBytes(plain);
        byte[] cipherBytes = new byte[plainBytes.Length];
        byte[] tagBytes = new byte[16];

        using AesGcm aes = new(key, 16);
        aes.Encrypt(nonce, plainBytes, cipherBytes, tagBytes);

        string nonceBase64 = Convert.ToBase64String(nonce);
        string cipherBase64 = Convert.ToBase64String(cipherBytes);
        string tagBase64 = Convert.ToBase64String(tagBytes);

        return $"{nonceBase64}:{cipherBase64}:{tagBase64}";
    }

    /// <summary>
    /// Decrypts a cipher text using AES-GCM with the specified key.
    /// </summary>
    /// <param name="cipher">The cipher text to decrypt, in the format 'nonce:cipher:tag'.</param>
    /// <returns>The decrypted plain text as a string.</returns>
    public static string Decrypt(string cipher)
    {
        lock (KeyLock)
        {
            return Decrypt(cipher, EncryptionKey);
        }
    }

    /// <summary>
    /// Decrypts a cipher text using AES-GCM with the specified key.
    /// </summary>
    /// <param name="cipher">The cipher text to decrypt, in the format 'nonce:cipher:tag'.</param>
    /// <param name="key">A 32-byte key to use for decryption. If not provided, a default key is used.</param>
    /// <returns>The decrypted plain text as a string.</returns>
    /// <exception cref="ArgumentException">Thrown if <paramref name="cipher"/> is null, empty, or consists only of white-space characters. Also thrown if
    /// <paramref name="key"/> is provided but is not a 32-byte array.</exception>
    /// <exception cref="ArgumentOutOfRangeException">Thrown if <paramref name="key"/> is not a 32-byte span.</exception>
    /// <exception cref="FormatException">Thrown if <paramref name="cipher"/> is not in the format 'nonce:cipher:tag'.</exception>
    /// <exception cref="DecoderFallbackException">Thrown if the decrypted bytes are no UTF-8 text.</exception>
    public static string Decrypt(string cipher, ReadOnlySpan<byte> key)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(cipher);
        ArgumentOutOfRangeException.ThrowIfNotEqual(key.Length, 32, nameof(key));

        string[] parts = cipher.Split(':');
        if (parts.Length is not 3)
            throw new FormatException("Cipher text must be in the format 'nonce:cipher:tag'.");

        byte[] nonce = Convert.FromBase64String(parts[0]);
        byte[] cipherBytes = Convert.FromBase64String(parts[1]);
        byte[] tagBytes = Convert.FromBase64String(parts[2]);
        byte[] plainBytes = new byte[cipherBytes.Length];

        using AesGcm aes = new(key, 16);
        aes.Decrypt(nonce, cipherBytes, tagBytes, plainBytes);

        return StrictUtf8.GetString(plainBytes);
    }

    private static void ReplaceKey(byte[] key)
    {
        lock (KeyLock)
        {
            byte[] oldKey = EncryptionKey;
            EncryptionKey = key;
            CryptographicOperations.ZeroMemory(oldKey);
        }
    }
}
