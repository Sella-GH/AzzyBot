---
title: Web services and Entity Framework Core
type: rules
summary: How a web service in C# protects its endpoints, reads requests, answers and changes its contract, and how Entity Framework Core is used for contexts, queries, writes, conflicts and retries.
audience: [agent, human]
covers: [BannedSymbols.txt]
last_reviewed: 2026-12-25
status: current
---

# Web services and Entity Framework Core

These rules apply to a web service with ASP.NET Core and to a program that reaches its database through Entity Framework Core, on top of the [C# coding rules](110-csharp-coding.md) and the [rules for services](280-csharp-services.md).
What holds for SQL and for migrations is in the page *SQL and databases*, in a project with a database.

## Who may call

1. **A web service asks for a signed-in caller by default, and an endpoint that is public says so with `AllowAnonymous`,** because [an endpoint that somebody forgets to protect](https://learn.microsoft.com/en-us/aspnet/core/security/authorization/secure-data) is then closed and not open:

   ```csharp
   builder.Services.AddAuthorizationBuilder()
       .SetFallbackPolicy(new AuthorizationPolicyBuilder().RequireAuthenticatedUser().Build());

   app.MapGet("/status", GetStatus).AllowAnonymous();
   ```

   No analyser reports a missing policy, so a test lists the public endpoints.
   An address without an endpoint then answers 401 as well, and so does a file that `UseStaticFiles` serves behind the authorisation.
   A service whose clients take a 401 for an expired session keeps the 404: a middleware before `UseAuthorization` answers it when `GetEndpoint()` finds nothing, and the public files are served before that middleware.
2. **A request that changes something and is signed in with a cookie is checked for antiforgery,** because [the browser sends the cookie](https://learn.microsoft.com/en-us/aspnet/core/security/anti-request-forgery) also with a request that another site started.
   `DisableAntiforgery` stands only at an endpoint without a cookie, or where a check of our own with a test takes its place.
3. **A public endpoint that signs in, sends a message, stores data or does costly work has a rate limit,** in the program or in the proxy that always stands in front of it, because one caller can otherwise use up the server or try passwords without end.
   Where the proxy holds the limit, the document of the server names it, and the program does not repeat the numbers.
4. **A service believes the forwarded headers only of [the proxies that it names](https://learn.microsoft.com/en-us/aspnet/core/fundamentals/servers/kestrel/security-considerations),** because these headers set the address, the scheme and the host of the caller.
   The variable `ASPNETCORE_FORWARDEDHEADERS_ENABLED` is never set, because every address may then send them.
   The host names of the service are fixed, in the proxy or in `AllowedHosts`.
   A service without a proxy serves HTTPS itself with HSTS, and an API redirects nothing from HTTP, because the first request has already sent its data in the clear.
5. **A service that signs cookies or tokens names the folder or the store of its data protection keys,** in the code or in the document of its server, because [the default depends on the machine](https://learn.microsoft.com/en-us/aspnet/core/security/data-protection/configuration/default-settings).
   Only the service reads and writes the keys, because whoever has them can sign in as anybody.
   They survive an update, because everybody is signed out without them.
6. **An API that nobody else uses publishes no OpenAPI document in production,** because [the document](https://learn.microsoft.com/en-us/aspnet/core/fundamentals/openapi/openapi-tools) shows every route, those of the administration included.
   The build writes it instead.

## Requests

1. **A wrong value in a query or a header is answered with 400 and never corrected in silence,** a page size out of bounds included, because the caller otherwise takes another result for the one that it asked for.
2. **A body is read asynchronously and as a stream** (`ReadFormAsync`, never `Request.Form`), because [a synchronous read blocks a thread](https://learn.microsoft.com/en-us/aspnet/core/fundamentals/best-practices).
   The server has a limit for the size, and an endpoint that needs more raises it for itself.
   No check relies on `ContentLength` alone, which can be `null`.
3. **`HttpContext` stays with its request,** because the server uses the object again for the next one.
   It is in no field, and work in parallel or in the background gets the values that it needs.
   A header that depends on the outcome is set in `Response.OnStarting`, because no header can change after the body has begun.
4. **A request that arrives twice has the effect of one,** because a client or a proxy repeats it when the answer is lost.
   A `DELETE` answers 204 also when nothing was there, and a `POST` that creates something finds the result of the first one.
5. **The key of a cache is built from checked values,** such as an id that exists, a constant or an enum, because [raw text from a request](https://learn.microsoft.com/en-us/aspnet/core/performance/caching/hybrid) lets anybody fill the cache or hit the entry of somebody else.
   A cache is never the only home of a value.

## Answers

1. **An HTTP API is a Minimal API, and a handler returns `TypedResults` and [declares every outcome](https://learn.microsoft.com/en-us/aspnet/core/fundamentals/minimal-apis/responses)** (`Results<Ok<Team>, NotFound>`), never `IResult`, because an outcome that nobody declared then fails the build.
   The banned-symbol list holds the class `Results`.
2. **Every error is answered with [problem details](https://learn.microsoft.com/en-us/aspnet/core/fundamentals/error-handling-api)** (`AddProblemDetails`, `UseExceptionHandler`, `UseStatusCodePages`), so a client reads one form.
   No answer holds the message of an exception or a stack trace, and no error type of our own is added.
3. **A list is answered as an object with `value` and `nextLink`,** because a plain list has no place for the address of the next page.
   The server sets the largest size of a page.
   The order ends with [a unique key](https://learn.microsoft.com/en-us/ef/core/querying/pagination), and the next page begins behind the last key and not after a number of rows, because rows are otherwise skipped or shown twice.
4. **An answer to a signed-in user carries `Cache-Control: no-store`,** which the API sets itself, because the browser otherwise keeps personal data on the disk after the user has signed out.
   A public answer is not meant.
5. **A released contract only grows,** because installed clients still read the old form.
   A route or a member is marked as deprecated before a later release removes it, another form gets another address, and the build compares the OpenAPI document with the released one.

## Contexts and entities

1. **A context serves one unit of work and never two tasks at once,** because [it does not support that](https://learn.microsoft.com/en-us/ef/core/dbcontext-configuration/).
   A singleton and a job in the background take one from the `IDbContextFactory<T>`.
2. **An entity is a `sealed class` and no record,** because [the context tracks an entity by its reference](https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/types/records) and a record compares values.
3. **An entity that changes after it was written has a [concurrency token](https://learn.microsoft.com/en-us/ef/core/saving/concurrency),** and the code says what happens on a conflict, because the later of two writers otherwise overwrites the earlier one and nothing reports it.
   One that is only added or deleted needs none.
   `ExecuteUpdate` checks no token, so its `Where` names it.
4. **`EnableSensitiveDataLogging` stands only below `#if DEBUG` or behind the switch for sensitive data,** because the values of the parameters are keys and names of users.

## Queries

1. **Filtering, sorting, counting and paging are part of the query,** because the program otherwise [loads the whole table first](https://learn.microsoft.com/en-us/ef/core/performance/efficient-querying), which no small test database shows.
   A `DbSet<T>` is never stored in an `IEnumerable<T>`, because everything after that runs in the program.
2. **A query that only reads uses [`AsNoTracking`](https://learn.microsoft.com/en-us/ef/core/querying/tracking) or selects the values that it needs,** because tracking costs memory and time.
3. **Lazy loading is not used,** because each access can then be a round trip that nobody sees in the code.
4. **A query that joins two collections says [`AsSplitQuery` or `AsSingleQuery`](https://learn.microsoft.com/en-us/ef/core/querying/single-split-queries) with the reason,** because the one repeats rows and the other can see a change between its parts.

## Writes

1. **Writes that are right only together share one `SaveChanges` or one transaction,** because [`ExecuteUpdate` and `ExecuteDelete` start none](https://learn.microsoft.com/en-us/ef/core/saving/execute-insert-update-delete), and a failure between two of them leaves half of the change.
   A context does not mix them with tracked changes of the same rows, because a tracked object keeps the old value.
2. **A program with a database server switches on the retries of the provider** (`EnableRetryOnFailure`), because the provider knows which errors pass.
   A transaction of our own then runs [inside the execution strategy](https://learn.microsoft.com/en-us/ef/core/miscellaneous/connection-resiliency), which refuses it otherwise, and its delegate has the same result when it runs twice.
3. **A deadlock is repeated by that strategy and never by a `catch` of our own,** because the provider for SQL Server counts [error 1205](https://learn.microsoft.com/en-us/sql/relational-databases/sql-server-deadlocks-guide) among the errors that pass.
   One that returns is fixed in the order of access or with an index.
4. **First data is written before the first request, by code that can run twice,** because a start can end in the middle.
   `HasData` holds only fixed data that changes with a migration.
   Only a program that runs in several instances uses [`UseSeeding` and `UseAsyncSeeding`](https://learn.microsoft.com/en-us/ef/core/modeling/data-seeding), which hold the lock of the migration.
