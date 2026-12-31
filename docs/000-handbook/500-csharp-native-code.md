---
title: Unsafe code and native functions in C#
type: rules
summary: When unsafe code is allowed, the limit for stackalloc, how long a method may use borrowed memory, and how a native function is declared and its error code read.
audience: [agent, human]
last_reviewed: 2026-12-26
status: current
---

# Unsafe code and native functions in C#

These rules bind C# code that handles memory itself or calls a function of the operating system or of a native library, on top of the [C# coding rules](110-csharp-coding.md).
<!-- conventions-check: allow link-first-mention - The folder can be missing -->
An ID that starts with RUL belongs to the analysers in `src/CodeRules.Analyzers`, and where a project does not have them, the review checks these rules.

## Unsafe code and borrowed memory

1. **`unsafe`, `Unsafe`, `MemoryMarshal` and `CollectionsMarshal` stand only where a native call needs them or a measurement shows the gain, and a comment says which,** because [neither the compiler nor the runtime](https://learn.microsoft.com/en-us/dotnet/standard/unsafe-code/best-practices) checks this code, and a fault shows far from its cause.
2. **One `stackalloc` takes at most 1024 bytes, and a length from a variable is checked first** (RUL0022), because a full stack ends the process and no `catch` helps.
   Microsoft calls this size [a reasonable upper bound](https://learn.microsoft.com/en-us/dotnet/standard/unsafe-code/best-practices).
   A larger buffer comes from `ArrayPool`.
3. **A method keeps no `Span` or `Memory` that it was given after it returns or its task ends,** because the owner may then use the buffer for [the data of somebody else](https://learn.microsoft.com/en-us/dotnet/standard/memory-and-spans/memory-t-usage-guidelines).
   The method that rents a buffer returns it, and only when nothing uses it any more.
   A parameter that is only read is a `ReadOnlySpan<T>` or a `ReadOnlyMemory<T>`.

## Native functions

1. **A native function or type of Windows is a line in `NativeMethods.txt`, and CsWin32 generates the code,** because nothing warns about a mistake in a signature that is written by hand.
   `NativeMethods.json` turns on the source generators of COM, which Native AOT needs.
   Only a function that the metadata of Windows does not hold, or one of another system, is declared by hand, with `LibraryImport`.
2. **A declaration by hand has the native names and [the closest types](https://learn.microsoft.com/en-us/dotnet/standard/native-interop/best-practices),** because a signature that differs from the native one breaks memory.
   Its structures are blittable and measured with `sizeof`, a callback is a function pointer, and a C `long` is a `CLong`.
3. **A function that sets an error code is declared with `SetLastError = true`, and the code is read directly after the failed call,** with `Marshal.GetLastPInvokeError`, because the next call overwrites it.
