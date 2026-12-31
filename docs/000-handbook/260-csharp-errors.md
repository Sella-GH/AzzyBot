---
title: Errors and resources in C#
type: rules
summary: What a catch names, how a cancellation is caught, when a failure is a return value, what a failed method leaves behind, exception types and messages, Dispose and unmanaged handles in C#.
audience: [agent, human]
covers: [.editorconfig]
last_reviewed: 2026-12-25
status: current
---

# Errors and resources in C#

These rules say how C# code reports a failure, catches one and releases what it holds, on top of the [C# coding rules](110-csharp-coding.md).
How an argument is checked is in [argument validation](110-csharp-coding.md#argument-validation).
<!-- conventions-check: allow link-first-mention - The folder can be missing -->
An ID that starts with RUL belongs to the analysers in `src/CodeRules.Analyzers`, and where a project does not have them, the review checks these rules.

## Catching

1. **A `catch` names the types that it handles** (CA1031), because one that takes everything also takes a bug and lets the program go on [in a state that nobody planned](https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/exceptions/).
   A filter that only leaves types out, such as `when (exception is not OperationCanceledException)`, still takes everything else (RUL0013):

   ```csharp
   catch (Exception exception) when (exception is HttpRequestException or IOException)
   {
       _logger.DownloadFailed(uri, exception);
   }
   ```

2. **A `catch` of everything stands only at the top of an operation or around a clean-up that must not fail,** with a suppression that gives its reason.
   The top is a handler, a job or an entry point, where nobody further up can still report the failure.
3. **A type that the runtime throws for a bug is caught only around code that we cannot correct,** such as `NullReferenceException` or `IndexOutOfRangeException`, because our own code is corrected instead.
4. **A cancellation is caught as `OperationCanceledException`, never as `TaskCanceledException`** (RUL0014), because [many asynchronous methods throw the base type](https://learn.microsoft.com/en-us/dotnet/standard/exceptions/best-practices-for-exceptions) and a `catch` of the derived one misses them.
   The time limit of `HttpClient` arrives as a cancellation too, and [its inner `TimeoutException`](https://learn.microsoft.com/en-us/dotnet/fundamentals/networking/http/httpclient) or the token of the caller tells it apart from a stop by the caller:

   ```csharp
   catch (OperationCanceledException exception) when (exception.InnerException is TimeoutException)
   {
       _logger.RequestTimedOut(uri);
   }
   ```

5. **A `catch` for a failed file operation names `IOException` and `UnauthorizedAccessException`,** because [the second one](https://learn.microsoft.com/en-us/dotnet/standard/io/handling-io-errors) does not derive from the first and appears on the machine of a user, not in a test.
   One that means only one of them says why in a comment.

## Reporting a failure

1. **What normal use produces is a return value, `null` or a `Try` method, and an exception is for a failure,** because throwing is slow and interrupts a debugger.
   Input that a person typed is normal use, so it goes through `TryParse` and not through a `catch` of `FormatException`.
2. **No method returns an error code or an exception for a failure,** because a caller can forget to look at it.
3. **A method that fails or is cancelled leaves nothing changed,** because [a caller expects no side effects](https://learn.microsoft.com/en-us/dotnet/standard/exceptions/best-practices-for-exceptions) from a call that threw, and a change that is half done is worse than the failure.
   A step that cannot be undone comes last, and everything before it is put back:

   ```csharp
   string booking = from.Withdraw(amount);
   try
   {
       to.Deposit(amount);
   }
   catch
   {
       from.Rollback(booking);
       throw;
   }
   ```

4. **No build throws an exception that another configuration does not throw,** because the program then behaves differently from the one that ships.
   A mistake that only a developer should see is a `Debug.Assert`.

## Exception types and messages

1. **A new exception type exists only where no type of the framework fits,** because a caller knows those already.
2. **An exception type that adds a property overrides `ToString()` and returns every added property with its value** (RUL0016), because a log shows [what `ToString()` returns](https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/exceptions/creating-and-throwing-exceptions).
   A secret stays hidden there too ([logs and messages](080-security.md#logs-and-messages)).
3. **A message is a whole sentence that says what failed and ends with a full stop** (RUL0017), because a developer reads it first and often without the code.

## Releasing what an object holds

1. **A disposable class is sealed and has a plain `Dispose` or `DisposeAsync`,** without `Dispose(bool)` and `GC.SuppressFinalize` (RUL0015), because [that pattern](https://learn.microsoft.com/en-us/dotnet/standard/garbage-collection/implementing-dispose) exists for derived classes and finalizers.
   A class that is meant to be inherited follows the whole pattern (CA1063, CA1816).
2. **A second `Dispose` does nothing,** because two owners may both release an object.
3. **A member that cannot work after `Dispose` throws `ObjectDisposedException`, itself or through what it uses,** and never does nothing in silence, because the caller otherwise does not learn of the mistake.
4. **A handle or a pointer that the program must release is held in a `SafeHandle`,** never in an `IntPtr` or `nint`, because the `SafeHandle` releases it exactly once, even after a forgotten `Dispose`.
   No type has a finalizer of its own (MA0055), because one is hard to write correctly.
   A handle that somebody else closes, such as a pseudo handle or a borrowed one, stays an `nint`.
   No analyser knows who owns a pointer, so the review looks for it.
