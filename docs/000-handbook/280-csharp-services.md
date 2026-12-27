---
title: Services, settings and HTTP clients in C#
type: rules
summary: How a container is checked, which lifetime a service has, how it is registered and resolved, how a host ends, how settings are read and checked, log categories, HTTP clients and retries.
audience: [agent, human]
covers: [BannedSymbols.txt]
last_reviewed: 2026-12-25
status: current
---

# Services, settings and HTTP clients in C#

These rules apply to code that uses a container for dependency injection, a host, options or an `HttpClient`, on top of the [C# coding rules](110-csharp-coding.md).

## The container

1. **Every host that a program builds checks the scopes and the whole graph when it is built, in every environment,** because a service that is missing or that a singleton captured then fails the start and not one path later.
   [The default builder](https://learn.microsoft.com/en-us/dotnet/core/extensions/generic-host) checks only in `Development`, and an empty one never:

   ```csharp
   ServiceProviderOptions containerChecks = new()
   {
       ValidateScopes = true,
       ValidateOnBuild = true
   };

   HostApplicationBuilder builder = Host.CreateEmptyApplicationBuilder(settings);
   builder.ConfigureContainer(new DefaultServiceProviderFactory(containerChecks));
   ```

   The check of the graph does not look into a factory, so what a factory resolves needs a test or a start of the program.
2. **No code builds a provider while it registers services,** because [the second container has singletons of its own](https://learn.microsoft.com/en-us/dotnet/core/extensions/dependency-injection/guidelines), which nobody disposes.
   A registration that needs a service takes the overload with `IServiceProvider`.
   The banned-symbol list holds `BuildServiceProvider`, and code that serves a caller without a container gets a suppression with its reason.
3. **A class gets what it needs through its constructor.**
   `GetRequiredService` stands only where no constructor reaches: in start-up code, in a factory of a registration, in a static handler and in a type that a framework creates.
   The constructor otherwise no longer says what the class needs, and a test cannot tell what to give it.
4. **A registration method stands in the namespace of its own project** (IDE0130), also in an application, because `Microsoft.Extensions.DependencyInjection` [belongs to the packages of Microsoft](https://learn.microsoft.com/en-us/dotnet/core/extensions/options-library-authors), and a method there can collide with one of theirs.

## Lifetimes and scopes

1. **A service without state is transient, and a singleton has state that is shared or expensive to create,** because [a transient service has no shared state to protect](https://learn.microsoft.com/en-us/dotnet/core/extensions/dependency-injection/guidelines).
   A cache, a lock, a connection and a subscription to messages are state.
2. **Code never disposes what the container gave it,** because the container does that when the scope ends, and another class may still use the object.
3. **A disposable type is not registered as transient,** because the container holds every one that it made until its scope ends, and the root scope ends with the process.
   Code that needs a short-lived one gets a factory and disposes what it creates.
4. **A scope is made with `CreateAsyncScope` and released with `await using`,** because a synchronous scope throws for a service that is only `IAsyncDisposable`.
   The banned-symbol list holds `CreateScope`.

## The end of a host

1. **A running host ends through `StopApplication` or `StopAsync`,** with the exit code in `Environment.ExitCode`.
   `Environment.Exit` stands only before the host exists or after it has stopped, because [the host does not stop its services for it](https://learn.microsoft.com/en-us/dotnet/core/extensions/generic-host), no `finally` runs, and logs that are not written yet are lost.
2. **No code sets `BackgroundServiceExceptionBehavior.Ignore`,** because the program then runs on without the service that failed.
   From .NET 11 on, [`RunAsync` throws](https://learn.microsoft.com/en-us/dotnet/core/compatibility/extensions/11/ihost-runasync-stopasync-throw-backgroundservice-failure) when a `BackgroundService` failed, so no code of our own sets the exit code for that.

## Settings

1. **Settings from the configuration are bound to an options class that is checked at the start,** because a wrong value then stops the start with its name:

   ```csharp
   services.AddOptionsWithValidateOnStart<MailSettings>().BindConfiguration(nameof(MailSettings));
   services.AddSingleton<IValidateOptions<MailSettings>, MailSettingsValidator>();
   ```

   The validator is [generated with `[OptionsValidator]`](https://learn.microsoft.com/en-us/dotnet/core/extensions/options-validation-generator) or written by hand, and never `ValidateDataAnnotations`, which uses reflection.
2. **`IOptions<T>` is for a value that is fixed after the start, and `IOptionsMonitor<T>` for one whose change has to reach a running object,** because [`IOptions<T>` never sees a reload](https://learn.microsoft.com/en-us/dotnet/core/extensions/options), and nothing reports the value that was missed.

## The category of a log

**Each class logs under [its own category](https://learn.microsoft.com/en-us/dotnet/core/extensions/logging/library-guidance),** with an `ILogger<T>` of its own type, because a borrowed one hides where a line came from.
A static class cannot be a type argument, so it takes `CreateLogger(typeof(StationRoutes))` of the `ILoggerFactory`.

## HTTP clients

1. **A client comes from the `IHttpClientFactory` where the program has a container, and no long-lived object keeps it in a field,** a typed client in a singleton included, because [a client that is kept misses a changed DNS entry](https://learn.microsoft.com/en-us/dotnet/core/extensions/httpclient-factory-troubleshooting).
   Without a container, one shared client has a `SocketsHttpHandler` with `PooledConnectionLifetime`.
   A client for each request that nobody manages [uses up the ports](https://learn.microsoft.com/en-us/dotnet/fundamentals/networking/http/httpclient-guidelines).
2. **A standard resilience handler calls `DisableForUnsafeHttpMethods`,** because it otherwise also repeats a `POST`, which can write the same record twice:

   ```csharp
   services.AddHttpClient(Name)
       .AddStandardResilienceHandler(static options => options.Retry.DisableForUnsafeHttpMethods());
   ```

   Where a repeat is safe, the reason stands at the registration instead.
3. **A client has one resilience handler,** because [the attempts of two multiply](https://learn.microsoft.com/en-us/dotnet/core/resilience/http-resilience).
4. **A loop of our own that repeats a failed operation has a largest number of attempts in a row, and each pause is longer than the last one or comes from the server,** because [many attempts with a short pause](https://learn.microsoft.com/en-us/dotnet/architecture/maui/accessing-remote-data) overload a service that is already near its limit.
