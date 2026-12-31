---
title: Asynchronous C# code
type: rules
summary: What an asynchronous method returns, takes and is called, waiting, argument checks, work that nobody awaits, time limits, locks, queues, threads and parallel work in C#.
audience: [agent, human]
covers: [.editorconfig]
last_reviewed: 2026-12-25
status: current
---

# Asynchronous C# code

These rules apply to every C# method that waits for something or hands work to another thread, on top of the [C# coding rules](110-csharp-coding.md).
<!-- conventions-check: allow link-first-mention - The folder can be missing -->
An ID that starts with RUL belongs to the analysers in `src/CodeRules.Analyzers`, and where a project does not have them, the review checks these rules.

## Signatures

1. **Return `Task` or `Task<T>`.**
   A [`ValueTask`](https://learn.microsoft.com/en-us/dotnet/api/system.threading.tasks.valuetask-1) stands only where a base type, an interface or a delegate asks for it, or where a measurement shows the gain and a comment names it.
   It may be awaited only once, and a second `await` can give a wrong result instead of an exception.
2. **A public asynchronous method takes a `CancellationToken` as soon as one call in it can use it, and passes it on** (MA0032, MA0040), because a caller must be able to stop it.
   One in which nothing can be stopped takes none, because a token without effect promises a stop that never happens.
   A test and the entry point of a program have none, and a method whose signature an interface or a base class fixes has one only when that signature does.
3. **The token is the last parameter, and only an `IProgress<T>` follows it** (RUL0011), so that a reader finds both without looking.
   This is the order of the [task-based asynchronous pattern](https://learn.microsoft.com/en-us/dotnet/standard/asynchronous-programming-patterns/task-based-asynchronous-pattern-tap).
4. **`async void` only for an event handler,** because nobody can await it or catch its exception.
   The whole body of the handler is in a `try` whose `catch` takes every exception and reports it, because one that leaves the handler ends the process.
5. **A method that returns nothing to await has no suffix `Async`, an `async void` handler included,** because [the suffix promises a task](https://learn.microsoft.com/en-us/dotnet/csharp/asynchronous-programming/task-asynchronous-programming-model) that the caller can await.
   RCS1047 reports it, and RUL0020 does on `async void`.
   RCS1046 asks for the suffix on `async void` too, so the shared settings replace it with MA0137 in the code behind a view, and a handler in another file suppresses it.
   A name that an interface, a base class or an event dictates stays.

## Waiting for a task

1. **Never block on a task** (MA0045), because the thread that waits may be the one that the task needs, and then both wait for ever.
   Where a synchronous signature leaves no choice, use `GetAwaiter().GetResult()` with a suppression and its reason.
   This exception does not hold on the main thread of a game engine, whose page also names the types, the timer and the queue that take the place of those here.
   `Result` and `Wait()` wrap the exception in an `AggregateException`, which [a `catch` for the real type misses](https://learn.microsoft.com/en-us/dotnet/standard/asynchronous-programming-patterns/task-exception-handling).
   The .NET library of SQLite has asynchronous methods that block all the same, so code calls its synchronous ones, as the page *SQL and databases* says in a project with a database.
   A static constructor or initialiser never waits at all, neither for a task nor for a thread, an event or a lock, because the runtime runs it [inside a lock of the type](https://learn.microsoft.com/en-us/dotnet/csharp/programming-guide/classes-and-structs/static-constructors).
   Hold the task in a `Lazy<Task<T>>` there, and await it where the value is used.
2. **Await a task instead of returning it** (RUL0012).
   A `using` or a `try` around the call then lasts as long as the task, and the method appears in the stack trace.
   The next rule has the one exception.
3. **A method that checks an argument is not `async`** (RUL0010).
   It checks, and then it returns the task of a second method, which is private and has `Core` before `Async` in its name.
   A wrong argument is a mistake of the caller, and this way its exception comes at the call and not at an `await` that stands elsewhere or never comes:

   ```csharp
   public Task<Station> GetAsync(string id, CancellationToken cancellationToken)
   {
       ArgumentException.ThrowIfNullOrWhiteSpace(id);

       return GetCoreAsync(id, cancellationToken);
   }

   private async Task<Station> GetCoreAsync(string id, CancellationToken cancellationToken)
       => await SendAsync(id, cancellationToken);
   ```

   An asynchronous iterator is split in the same way, and its `[EnumeratorCancellation]` stands in the second method, because it has no effect in a method without `yield`.
4. **A `TaskCompletionSource` is created with `TaskCreationOptions.RunContinuationsAsynchronously` (RUL0019) and completed on every path,** with success, failure and cancellation alike.
   Without the option the code after the `await` runs inside the call that completes the task and blocks it, and [a path without completion](https://learn.microsoft.com/en-us/dotnet/standard/asynchronous-programming-patterns/complete-your-tasks) lets the caller wait for ever.
   Where two paths can meet, use `TrySetResult` and its siblings, because the second completion otherwise throws.
5. **Code that follows a task stands after an `await`, never in `ContinueWith`,** because a continuation also runs after a failure and [hides the exception](https://learn.microsoft.com/en-us/dotnet/csharp/asynchronous-programming/) unless it looks for it.
   The banned-symbol list holds every overload.
6. **A `FileStream` that is used with `await` is opened with `FileOptions.Asynchronous`,** because without it [the asynchronous call can block a thread](https://learn.microsoft.com/en-us/dotnet/csharp/asynchronous-programming/using-async-for-file-access).
   `File.OpenRead` and `File.Create` do not set the option, so they are for synchronous use, and no analyser reports them.

## Work that nobody awaits

**A task is awaited, returned to an owner that awaits it, or handed to the tracker of the application.**

1. **`_ =` never stands in front of a task** (RUL0018), because it only hides that [nobody sees its exception](https://learn.microsoft.com/en-us/dotnet/standard/asynchronous-programming-patterns/keep-async-methods-alive).
   MA0134 reports a task without it.
2. **The tracker keeps the task until it ends, logs its failure and returns nothing,** so that no caller has to remember either.
3. **The end of the program waits for every task that still runs, with a time limit,** because the process otherwise ends in the middle of the work, and without a limit one task that hangs keeps it open.

```csharp
_tracker.Track(RefreshStatusAsync(cancellationToken));

// At the end of the program
await _tracker.WaitForAllAsync(limit.Token);
```

## Time limits and locks

1. **A time limit is a linked token that the operation gets,** and whoever creates the source disposes it:

   ```csharp
   using CancellationTokenSource limit = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
   limit.CancelAfter(TimeSpan.FromSeconds(30));
   await DownloadAsync(uri, limit.Token);
   ```

   `WaitAsync` on a task ends only the waiting, and [the operation goes on](https://learn.microsoft.com/en-us/dotnet/standard/asynchronous-programming-patterns/cancel-non-cancelable-async-operations).
   It is for an operation that takes no token, and then somebody still observes how that operation ends.
2. **A `SemaphoreSlim` is released in the `finally` of a `try` that starts right after its `WaitAsync`,** because after an exception it otherwise stays taken and every later caller waits for ever.
   It is the lock around an `await`, which `lock` does not allow.
3. **A method that takes a token and computes in a loop calls `ThrowIfCancellationRequested` in each pass,** because nothing else in such a loop looks at the token.
4. **A change of a single number or reference uses `Interlocked`, and a `lock` is for changes that belong together,** because [`Interlocked` is faster](https://learn.microsoft.com/en-us/dotnet/standard/threading/managed-threading-best-practices) and cannot deadlock.

## Threads and parallel work

1. **`Task.Run` is for work that computes, never for work that waits,** because waiting needs no thread.
2. **`Task.Factory.StartNew` is only for an option that `Task.Run` does not have, and names its scheduler** (CA2008).
   With an asynchronous lambda it gives a task inside a task, and awaiting the outer one ends too early.
3. **No code creates a `Thread` or uses the `ThreadPool` itself,** because [a task](https://learn.microsoft.com/en-us/dotnet/standard/parallel-programming/task-based-asynchronous-programming) has a result, hands its exception to the caller and can be cancelled.
   The banned-symbol list holds both, and a framework that needs a thread of its own is the exception, with a suppression and its reason.
4. **A job that repeats is a loop over a `PeriodicTimer`, never a `System.Threading.Timer`,** because that one [does not wait for the pass before](https://learn.microsoft.com/en-us/dotnet/core/extensions/timer-service), so two passes can overlap.
   The banned-symbol list holds it, and the timer of a user interface is not meant.
5. **A queue between a producer and a consumer is a bounded `Channel` that names its full mode,** because [an unbounded one](https://learn.microsoft.com/en-us/dotnet/core/extensions/queue-service) grows until the memory is full when the consumer is slower.
   The banned-symbol list holds the unbounded ones.
6. **An object that allows one operation at a time never gets two,** such as [a `DbContext`](https://learn.microsoft.com/en-us/ef/core/miscellaneous/async), because `Task.WhenAll` over two of its calls compiles and fails only at run time.
   Work that runs at the same time gets an object of its own.
7. **A loop becomes parallel only after a measurement that shows the gain, and its passes share no state,** because [a short loop gets slower](https://learn.microsoft.com/en-us/dotnet/standard/parallel-programming/potential-pitfalls-in-data-and-task-parallelism) and shared state brings races.
   A body with `await` runs in `Parallel.ForEachAsync`, because the other loops do not wait for it (MA0147).
