---
title: Security in C#
type: rules
summary: The types and calls with which C# code keeps the security rules - secrets in memory and in records, encryption, comparisons, named pipes, paths, sizes, enums, patterns, strict decoding and metrics.
audience: [agent, human]
covers: [BannedSymbols.txt]
last_reviewed: 2026-12-29
status: current
---

# Security in C#

The [security page](080-security.md) says what holds in every language and why.
This page names the types and calls with which C# code does it, and what no analyser sees.

## Secrets and keys

1. **On Windows a secret of the user goes into the [Credential Locker](https://learn.microsoft.com/en-us/windows/apps/develop/security/credential-locker) or through `ProtectedData`,** because both bind it to the account.
2. **A buffer with a key is cleared with `CryptographicOperations.ZeroMemory` in a `finally`, and a cryptographic object is disposed,** because [the key otherwise stays in memory](https://learn.microsoft.com/en-us/dotnet/standard/security/how-to-encrypt-xml-elements-with-asymmetric-keys) until something overwrites it.
   A key that was read as a `string` cannot be cleared, so new code reads it into a buffer.
   `SecureString` is not used, because [it encrypts nothing outside Windows](https://learn.microsoft.com/en-us/dotnet/api/system.security.securestring).
3. **A record with a secret [leaves it out of its text](100-csharp-language.md#records-and-structs),** because the compiler writes a `ToString` that prints every public property.

## Encryption and comparison

1. **`AesGcm` encrypts, and `RandomNumberGenerator` fills a new nonce for each message:**

   ```csharp
   using AesGcm aes = new(key, tag.Length);
   RandomNumberGenerator.Fill(nonce);
   aes.Encrypt(nonce, plain, cipher, tag);
   ```

   The banned-symbol list holds `Aes`, because it does not notice a changed message, and a format of somebody else that asks for it gets a suppression with its reason.
2. **`CryptographicOperations.FixedTimeEquals` compares a secret,** never `==` or `SequenceEqual`, whose [duration tells how much was right](https://learn.microsoft.com/en-us/dotnet/standard/security/vulnerabilities-cbc-mode), and no analyser reports these two.
3. **`TrustServerCertificate=true` in a connection string switches the check of the certificate off, and no analyser reports it,** so the review looks for it.
   It comes from a setting that is `false` by default and never stands in the code, because the same code also reaches a database on another machine.
   CA5359 reports a callback that accepts every certificate.

## Named pipes

**Both ends of a named pipe set `PipeOptions.CurrentUserOnly`,** because [another account](https://learn.microsoft.com/en-us/windows/apps/develop/communication/interprocess-communication) can otherwise own or open it.

## Outside input

1. **A path from outside is built with `Path.GetFullPath` and compared with `Ordinal`, on Windows with `OrdinalIgnoreCase`,** because `Path.Combine` returns an absolute second path unchanged:

   ```csharp
   string root = Path.TrimEndingDirectorySeparator(Path.GetFullPath(folder)) + Path.DirectorySeparatorChar;
   string target = Path.GetFullPath(name, root);
   StringComparison comparison = OperatingSystem.IsWindows() ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal;
   if (!target.StartsWith(root, comparison))
       throw new InvalidDataException("The name leads out of the folder.");
   ```

   Linux tells `Data` and `data` apart, so a comparison that ignores case lets a name into the folder beside.
   Windows does not, and there `GetFullPath` can change the case of a path with a `~`, so an exact comparison refuses a name that stays inside.

2. **A buffered call of `HttpClient` has its limit in `MaxResponseContentBufferSize`,** whose default is 2 GB.
   After `HttpCompletionOption.ResponseHeadersRead` that limit does not apply, so the code calls `LoadIntoBufferAsync` with one or counts the bytes of the stream.
3. **A number becomes an enum only after `Enum.IsDefined`,** because a cast accepts any number.
   A `[Flags]` value is compared with the mask of its members instead, because `IsDefined` refuses a combination.
4. **Text goes into a pattern through `Regex.Escape`,** because it otherwise [changes what matches or runs for a very long time](https://learn.microsoft.com/en-us/dotnet/standard/base-types/best-practices-regex), and a pattern that a person types has a time limit whose `RegexMatchTimeoutException` is handled.
5. **`new UTF8Encoding(encoderShouldEmitUTF8Identifier: false, throwOnInvalidBytes: true)` decodes strictly,** because `Encoding.UTF8` [puts another character](https://learn.microsoft.com/en-us/dotnet/core/extensions/best-practices-for-developing-world-ready-apps) in the place of a wrong byte.
   The caller handles the `DecoderFallbackException` as invalid input.
6. **The rules CA3001 to CA3012 do not follow the input of a Minimal API,** only [the sources that they know](https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/quality-rules/ca3003), so a handler without a finding is not checked yet, and a test sends it a wrong value.

## Metrics

**A `Meter` comes from the `IMeterFactory`,** because [a static one](https://learn.microsoft.com/en-us/dotnet/core/diagnostics/metrics-instrumentation) mixes the numbers of two tests.
An `ActivitySource` [may be static](https://learn.microsoft.com/en-us/dotnet/core/diagnostics/distributed-tracing-instrumentation-walkthroughs), because it hands out no numbers that a test adds up.
