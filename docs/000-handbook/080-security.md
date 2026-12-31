---
title: Security
type: rules
summary: Secrets, logs, connections and encryption, how outside input is treated, which permissions a token gets, what telemetry and personal data need, and how a vulnerability is reported.
audience: [agent, human]
last_reviewed: 2026-12-30
status: current
---

# Security

These rules apply to code, tests, logs, documents, commit messages, issues and pull requests.

## Secrets and identifiers

1. **No secret, real host name, contact address or personal data goes into a file, a test, an issue or a pull request.**
   Git keeps every commit, so a secret that was committed once has to be revoked, and removing it from the tree is not enough.
   Write a placeholder of lower-case words in angle brackets instead, such as `<your host>` and `<api key>`.
2. **A program reads its secrets from a secret store of the platform, environment variables or a settings file outside Git, never from a constant,** which Git keeps with every commit.
   A secret never stands in the parameters of a script that is started, because other programs on the machine can read a command line.
   Between the functions of a PowerShell script it may be a text, and a user name with its password is a `[pscredential]`.
   How the build of an image gets one is on the page *Containers*, in a project with a Dockerfile.
3. **Settings of one machine are never committed:** user settings, files with credentials, build output, local databases and logs.
   The project lists them in its [.gitignore](../../.gitignore), so that none is staged by accident.
4. **Test data is anonymised.**
   A recorded answer keeps no real host, name, address or key, and a test of the project must fail when a committed file holds one, because a person overlooks one value in a long file.
5. **A secret scan reads the whole history, not only the diff,** because a secret in an earlier commit is just as public.
   A reviewed false positive goes into the ignore file of the scanner with its fingerprint, and history is not rewritten for it.
6. **Leave the user name out of a path** in a log, a screenshot, a document and an error report, because it names a person.
7. **Development and tests use keys, tokens and databases of their own, never those of production,** because a value leaks from a development machine in [far more ways](https://learn.microsoft.com/en-us/aspnet/core/security/app-secrets) than from a server.
   No secret is part of what ships.
8. **A program on the machine of a user keeps the secrets of that user in the store of the system or encrypted for the user,** never in plain text in its settings, because every program of the user can read that file and backups copy it.

9. **A secret holds one value, and no JSON or YAML,** because a log hides only the exact text of a secret, so a part of it stays readable.
10. **A value that a workflow derives from a secret, such as its Base64 form, is hidden before anything else uses it** (`printf '::add-mask::%s\n' "${value}"`), because the log does not know the new form.

## Logs and messages

1. **Never log a secret, the value of a setting or the content of a file,** and keep them out of exception messages, because both reach log files, error reports and issues.
   Log paths, counts and names of operations instead.
   The text of an exception may show the data that the exception carries, because that data explains the failure, but never a secret.
2. **A secret never goes into an address.**
   Send it in a header or in the body, because logs and proxies keep addresses.
3. **Of an address that a user typed, only the origin goes into a log, an exception message or an error report:** the scheme, the host and the port.
   The rest may hold a token, and an exception message ends up in the log and in the report.
4. **A trace and a metric carry only fixed names,** such as the operation, the method and the template of the path, and never a host, a value or an exception message, because they leave the machine by design.
   A metric is named in lower case with dots and states its unit, and a time is in seconds, because tools read names of [that form](https://opentelemetry.io/docs/specs/semconv/general/naming/) and a published name is hard to change.
5. **Clean a text from outside before you log it.**
   Replace line breaks and other control characters, because such a text can otherwise add a line to the log that looks like one of the program.
6. **Check what the HTTP client logs by itself.**
   Its default logging can write headers and whole addresses, so turn it off or filter it where a request carries a secret.
7. **An object that holds a secret leaves it out of its own text form,** because one log line that prints the object otherwise shows it, and nothing in that line looks wrong.

## Connections and encryption

1. **A client connects through TLS** (`https`, `wss`), because plain traffic can be read and changed on the way.
   Plain `http` stands only for the machine itself or for a service inside one container network, and the code says which.
   An address that somebody configures may be `https`.
2. **No program accepts a certificate that fails the check,** neither through a callback nor through a connection string, because the connection is then [encrypted to whoever answers](https://learn.microsoft.com/en-us/security/engineering/cryptographic-recommendations).
   There are two exceptions: a development machine, and a connection that never leaves the machine, because nobody stands between its two ends.
   The switch for them is off until somebody sets it.
3. **A secret, a token, a signature or a hash that decides about access is compared in constant time,** because a comparison that stops at the first difference tells by its duration how much of the value was right.
4. **Data is encrypted with a method that also notices a change, such as AES-GCM, and with a new random nonce for each message,** because encryption alone does not notice a changed message, and a nonce that comes twice gives the content away.
5. **Stored data that is encrypted or signed begins with a version of its format,** which fixes the method and the key, because both are replaced one day and the old data must still be readable.
6. **A key is cleared from memory after its last use where the language can do it,** because a dump or the page file can otherwise hold it.
7. **A channel between two programs on one machine admits only the user who runs them,** because another account could otherwise open it or offer it first.
   One that crosses this border has access rights of its own, and the length of a message is checked before its buffer is made.

## Outside input

1. **Outside input is untrusted until it is checked.**
   That covers a path, an address, an archive entry, a registry value, a file name, a version argument, a request body, and the answer of a server, which may be misconfigured or taken over.
2. **Check a value before it reaches a path, a command, a query, an address or markup, and add a test for every rule that you touch,** because a check without a test is removed by accident.
   No analyser stands in for the test, because it follows a value only through the code and the sources that it knows.
3. **Every value in an address is escaped,** and an empty segment, `.` and `..` are rejected, because such a value leads the request to another place.
4. **SQL is parameterised.**
   A value never becomes a part of the text of a statement.
   A connection string is put together by the builder of its provider and never by joining text, because a value with a semicolon otherwise adds or replaces a setting.
5. **Text from outside is shown as text, never as markup,** and an address from outside becomes a link only when its scheme is `http` or `https`.
6. **A server checks everything that it accepts,** whatever a client has checked before.
   The checks of a client give quick feedback and are never the only ones, because anybody can send a request without that client.
7. **Unpack an archive into a new, empty folder, and move its content to its place only after a check.**
   Refuse a path that leads out of the folder, a link, a name that comes twice, and more entries or bytes than the program expects, because an archive can otherwise overwrite a file elsewhere or fill the disk.
8. **An address that a user or a feed supplies leads only to public targets.**
   Refuse loopback, link-local and private addresses when the connection opens, and again after each redirect, because a public name can resolve to a private address and a stranger would reach the services of the internal network through the program.
   A project whose users run a server at home may allow private targets, and a page of the project then says for which addresses and why.
9. **A redirect leads to a path of our own or to a target from a list in the code or the settings,** because a link to our own host can otherwise end on [a page of somebody else](https://learn.microsoft.com/en-us/aspnet/core/security/preventing-open-redirects) that asks for the password.
10. **A name from outside is cut down to a file name or taken from a list.**
    Where it may contain folders, the full path is built first and must begin with the target folder and its final separator, because `..` leads out of the folder, and without the separator a neighbour with a longer name passes too.
11. **A program sets the largest size of an answer that it reads,** because a server that is faulty or taken over can otherwise fill the memory or the disk.
12. **A server that takes a file sets its largest size and allows a short list of types.**
    It stores the file outside the folder of the application, under a name that it builds itself, never over another file, and checks the content before it serves the file, because an uploaded file is [often the first step](https://learn.microsoft.com/en-us/aspnet/core/mvc/models/file-uploads) to code that runs on the server.
13. **A number that selects one of several fixed values is checked against them before it is used,** because the conversion alone accepts any number.
14. **Text from outside is escaped before it becomes a part of a regular expression,** because it can otherwise change what matches or run for a very long time.
    Where a person is meant to type the whole expression, it has a time limit, and the program handles the end of that time.
15. **Text that is stored, compared or written back is decoded strictly,** so that a wrong byte is an error, because the usual decoder replaces it without a word and the changed text goes on.
    Text that is only shown may be decoded without an error, because an excerpt for a message must not fail itself.

## Permissions

1. **A token, an app or a job gets only the permissions that its work needs, and only on the repositories where that work is,** because its key can do everything that was granted.
2. **Prefer a short-lived token to a stored one,** such as the token of a run or a login through OpenID Connect, because a stored key can be copied and used later.

## Dependencies

1. **Set up the build to fail on a package with a known vulnerability,** so that none ships unnoticed.
   An advisory without a fixed version is suppressed for its address only, with the reason and the date, so the next one is still reported.
2. **Each package has exactly one source,** so a package of the same name from another source cannot take its place.
3. **No new dependency on a package that is marked as deprecated,** because it gets no fix any more, also for a weakness that nobody knows yet.
   An update of the dependencies lists the deprecated ones, and each gets a replacement or an issue.
4. **An extension of `gh` is installed only after a look at its source, and with a fixed version,** because it runs with the sign-in of whoever starts it and can do everything that this account may.
   The look answers what it sends and where, what it changes, and who can publish a release of it.
   `gh extension install <owner>/<extension> --pin <version>` fixes the version, so no later release runs unseen.
   One that does not come from GitHub itself also needs the owner's yes before the installation.
   Remove one that was only tried, and look first whether `gh` has the command itself by now.
   The page [Commits and pull requests](040-commits-and-prs.md#reports) names the one that a report needs.
5. **An extension of `gh` gets a new version only after a look at what changed since the installed one,** because the new code runs with the same sign-in.
   Remove it with `gh extension remove <extension>`, install the new version with `--pin` as before, and change the version in the page that names it.
   Never use `gh extension upgrade --force`, because it takes the newest version in spite of the pin, and so one that nobody has read.
   Without `--force`, `gh` refuses to upgrade a pinned extension.

## Telemetry

These rules apply where a product sends usage or error data.

1. **Nothing is sent before the user has agreed, and nothing after a no,** not even an anonymous sign of life.
   Each kind of data has a choice of its own, which is off at first.
2. **Never call the data anonymous when it carries an identifier of the installation.**
   It is pseudonymous, and the privacy text says so.
3. **Personal data is removed on the device, before the report leaves it,** because a rule on the server works only after the data has arrived.
4. **A change of what is collected or stored changes the privacy text in the same change,** so the text is true on every day.

## Personal data

**Personal data is collected only for a purpose that the pull request names, and has a date or an event after which it is deleted,** because data that nobody holds cannot leak, and nobody has to protect it.
A field of a form, a column of a table and a line of a log count, not only [what a product reports](#telemetry).

## Reporting a vulnerability

1. **Never open a public issue, discussion or pull request about a vulnerability,** because it shows the weakness to everyone before a fix exists.
   A public repository says in its `SECURITY.md` how to report one in private, and in a private repository it goes to the owner directly.
2. **A security review and its evidence stay out of a public tree, its commits and its pull requests.**
   A fix says what it changes and not how the old behaviour could be attacked, because not every user has the fix yet.
