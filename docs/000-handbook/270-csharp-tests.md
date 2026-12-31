---
title: Tests in C#
type: rules
summary: Where C# tests stand and what they are named, what a test may not hold, doubles and set-up, waiting, the state of the process, the database of a test and when a test may be skipped.
audience: [agent, human]
last_reviewed: 2026-12-26
status: current
---

# Tests in C#

These rules bind the test projects of C# code, on top of what holds for [tests in every language](070-code-layout.md#tests).
<!-- conventions-check: allow link-first-mention - The folder can be missing -->
An ID that starts with RUL belongs to the analysers in `src/CodeRules.Analyzers`, and where a project does not have them, the review checks these rules.

## Projects and names

1. **The tests of a project are in `tests/<Project>.Tests`,** which has the folders of the project that it tests.
2. **Tests that need a database or a running server are in `tests/<Project>.IntegrationTests`,** because [the others stay fast](https://learn.microsoft.com/en-us/dotnet/core/testing/unit-testing-best-practices) and need no package of the infrastructure.
   Both projects run in every check.
   The shared build settings know a test project by these two endings of its name, so another ending makes an ordinary library of it.
   <!-- conventions-check: allow link-first-mention - The file can be missing -->
3. **Tests use xunit v3 on Microsoft.Testing.Platform,** switched on in `global.json`, so one runner serves the command line, the editor and the checks.
   A test project references neither `Microsoft.NET.Test.Sdk` nor an adapter for VSTest, because both belong to the older runner, and templates add them out of habit.
4. **A helper that several test projects need goes into a class library of its own** that is no test project, instead of being copied.
   It is called `<Product>.TestSupport`, so that nobody takes it for a test project or for a part of the product.
5. **The rules on tuples, read-only collections and the split of an asynchronous method that checks an argument do not bind test projects,** because nobody else calls them.
6. **A test has a `PascalCase` name without underscores that says what is expected and when,** such as `ParseRejectsAnEmptyName` (CA1707).
   One form for every method needs no exception for tests, and the name still says what broke.
   An asynchronous test ends in `Async` like every other asynchronous method (RCS1046).

## What a test holds

1. **A test sets up, then acts, then asserts,** separated by blank lines and without comments that name the parts, so that a reader sees at once what is tested.
2. **A test method has no `if`, no `switch` and no loop** (RUL0027), because [logic in a test](https://learn.microsoft.com/en-us/dotnet/core/testing/unit-testing-best-practices) can have errors of its own, and then nobody trusts the test.
   A list of cases is a `[Theory]`, a check of each element is `Assert.All`, and any other logic goes into a helper outside the test method.
3. **A test reaches its own code through public and internal members,** never through reflection or `UnsafeAccessor`, because a private method is a detail, and its right result says nothing about its use.
4. **A test checks the type and the properties of an exception and not the wording of its message,** because a better wording should not break a test.
   It checks the text only where the text is the behaviour: a user or a caller acts on it, or it must not hold a secret.
5. **A test asserts no exact text that a named culture formats,** because [the data of a culture](https://learn.microsoft.com/en-us/dotnet/core/extensions/best-practices-for-developing-world-ready-apps) comes from the operating system and changes.
   It asserts invariant text, or builds the expected text with the same culture.
6. **A format that a program stores has a test that reads a file written by a released version,** the earliest one that is still supported, because a test that writes its file itself reads only what the code of today writes.
   Nobody writes that file again, and a new form of the format gets a file of its own.

## Doubles and set-up

1. **A test double is a class named `Fake...`,** and its variable in the test is `mock...` where the test asserts on it and `stub...` where it does not, because the name then says whether the double decides the result.
2. **A clock and a logger for a test come from the packages of Microsoft,** `FakeTimeProvider` from `Microsoft.Extensions.TimeProvider.Testing` and `FakeLogger` from `Microsoft.Extensions.Diagnostics.Testing`, because a double of our own repeats them with fewer features.
3. **What a test needs comes from a helper method that it calls,** and a constructor sets up only what every test of the class needs, because a common set-up hides what one test needs.

## Tests that stand alone

1. **A test runs alone and in any order.**
   It shares no state that changes with another test, and what it writes goes into a folder or a database of its own.
2. **A test does not change the current directory, an environment variable, the default culture or other state of the process** (RUL0026), because [tests run in parallel](https://learn.microsoft.com/en-us/dotnet/core/testing/mstest-analyzers/mstest0075) and another one then fails by chance.
   Where the behaviour depends on it, the class is in a collection with `DisableParallelization` and restores the value.
3. **A test waits for a signal of what it expects, or advances a fake clock,** and never waits a fixed time, which is too short on a busy machine and wasted on a fast one.
   A real delay stands only in a helper that asks again and again up to a time limit, or where nothing gives a signal, with a comment.
4. **No test is run again automatically.**
   One that fails now and then is a defect of the test or of the code and gets an issue, because a second run would hide it.
5. **Every test run has a hang limit and leaves a dump when a test hangs or the process crashes,** because a run without one waits for ever, and nobody can say afterwards where it stood.
   Every test project references `Microsoft.Testing.Extensions.HangDump` and `Microsoft.Testing.Extensions.CrashDump` for that, and the command takes the limit with `--hangdump-timeout`.
   A dump can hold secrets and is never uploaded from a public repository.
6. **A test skips itself only for what the operating system, the rights of the account or the build cannot do, and says why,** because a run with skipped tests is as green as one that checked everything.
   A live test that a person switches on is skipped too, and a missing database or service makes a test fail.

## Tests with a database or a server

1. **A test whose result depends on a query, a constraint or a transaction runs against the database system of the product,** because [another one](https://learn.microsoft.com/en-us/ef/core/testing/choosing-a-testing-strategy) compares text differently and translates other queries.
   SQLite stands in only where the database does not matter for what the test checks, and the in-memory provider of Entity Framework Core never does.
2. **A web application has at least one test that starts its real `Program` with `WebApplicationFactory` and calls an endpoint,** because [only that one](https://learn.microsoft.com/en-us/aspnet/core/test/integration-tests) covers the registration that production runs.
   Other tests may build a smaller host.
