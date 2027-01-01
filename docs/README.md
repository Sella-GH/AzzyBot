---
title: Documentation index
type: index
summary: Every document under docs/, by folder, with its summary.
audience: [agent, human]
last_reviewed: 2026-12-27
status: current
---

# Documentation index

Read [AGENTS.md](../AGENTS.md) first: it holds the commands, the hard rules and the review guidelines.
The [handbook overview](000-handbook/000-overview.md) says which page to read for which task.

The index is generated from the front matter of the documents with `pwsh scripts/Test-Documentation.ps1 -WriteIndex`.
Change the title or the summary in the document and never here ([the index](000-handbook/030-documentation.md#the-index)).

<!-- docs-index:start -->
## Handbook

| Document | Summary |
|---|---|
| [Handbook overview](000-handbook/000-overview.md) | Which page of the handbook to read for which task, which document owns which kind of fact, and how the pages are numbered. |
| [Repository map](000-handbook/005-repository-map.md) | What each folder and key file of AzzyBot holds, what to read for the tasks that only this project has, and which file or document owns each fact of the project. |
| [Working rules](000-handbook/010-working-rules.md) | Scope, the gate, pushes and merges, follow-ups, owner's rules, the running program, framework first, shared code, dependencies and releases. |
| [Issues and labels](000-handbook/020-issues-and-labels.md) | The six issue types, the four general area labels, and the GitHub relationships that link related issues, with their commands. |
| [Documentation standard](000-handbook/030-documentation.md) | Where each kind of document lives, the document types, the front matter and writing rules, the size limits, the entry points and the documentation pass after every change. |
| [Commits and pull requests](000-handbook/040-commits-and-prs.md) | How commit subjects and pull requests are written, which changes get a report with screenshots or numbers, how pull requests merge, and why no text names a coding assistant. |
| [Writing style and comments](000-handbook/050-writing-style.md) | British English, no em or en dashes, no semicolons in user texts and comments, directions and versions, the capitals of interface text, the spellings an identifier keeps, and when to comment. |
| [Code review](000-handbook/060-code-review.md) | The baseline that every pull request is checked against, the five review guidelines that always apply, the automatic review loop, how to wait for a person, and how a finding is reported. |
| [Code layout](000-handbook/070-code-layout.md) | What one file holds and that it does one job, how folders and files are named, where tests and shared helpers live, how many tests a behaviour has, and how a resource is released. |
| [Security](000-handbook/080-security.md) | Secrets, logs, connections and encryption, how outside input is treated, which permissions a token gets, what telemetry and personal data need, and how a vulnerability is reported. |
| [Community files](000-handbook/090-community-files.md) | Which community files a public repository keeps, who reads each, what each holds, and the rules of the readme, the issue forms, the security policy and the credits. |
| [C# language features](000-handbook/100-csharp-language.md) | The C# language version, the language features the code uses and where, collection arguments, labelled jumps, closed hierarchies and unions, and the form of records and structs. |
| [C# coding rules](000-handbook/110-csharp-coding.md) | Types and names, one type per file, braces, patterns, collections, expressions, texts, events, comments, constants, points in time, files, argument validation, logging and tests. |
| [C# rules for JSON, Native AOT and analysers](000-handbook/120-csharp-json-aot-and-analysers.md) | Source-generated JSON, Native AOT and trimming, invariant formatting, analysers and warnings, suppressions, banned symbols, reproducible builds, targets of our own and Runtime Async. |
| [C# rules for apps](000-handbook/140-csharp-apps.md) | Kind folders with areas, constants, names of helpers, one-line XML summaries, building and publishing, asynchronous code, applications for Windows and versions. |
| [Code rules of AzzyBot](000-handbook/145-code-rules-of-azzybot.md) | The rules that only AzzyBot has, for its DSharpPlus packages, AzuraCast, start and stop, commands, names that others depend on, stored values, the culture of texts, the changelog and branches. |
| [Move to a new .NET major version](000-handbook/150-dotnet-major-move.md) | How a repository moves to a new .NET major version - readiness, six phases in a fixed order, the release freeze, rules for every phase, the close-out and how to check the result. |
| [PowerShell rules](000-handbook/170-powershell.md) | The PowerShell version, the form of a script, names, parameters, help texts, modules, and the analyser and formatter with one settings file and its suppressions. |
| [Working on Windows](000-handbook/200-windows-tooling.md) | Pitfalls of a Windows workstation and their solutions - line endings, Git Bash paths, the executable bit, signed commits, texts for GitHub, containers and screenshots. |
| [GitHub Actions](000-handbook/230-github-actions.md) | Pitfalls of GitHub Actions and the gh command line and their solutions - what starts a run, files and artifacts, steps, Dependabot, stacks, releases and the cost of a job. |
| [The RUL analysers for C#](000-handbook/240-rul-analysers.md) | What each of the analysers RUL0001 to RUL0029 in src/CodeRules.Analyzers reports and skips, how a project gets them, and how one is switched off. |
| [Asynchronous C# code](000-handbook/250-csharp-async.md) | What an asynchronous method returns, takes and is called, waiting, argument checks, work that nobody awaits, time limits, locks, queues, threads and parallel work in C#. |
| [Errors and resources in C#](000-handbook/260-csharp-errors.md) | What a catch names, how a cancellation is caught, when a failure is a return value, what a failed method leaves behind, exception types and messages, Dispose and unmanaged handles in C#. |
| [Tests in C#](000-handbook/270-csharp-tests.md) | Where C# tests stand and what they are named, what a test may not hold, doubles and set-up, waiting, the state of the process, the database of a test and when a test may be skipped. |
| [Services, settings and HTTP clients in C#](000-handbook/280-csharp-services.md) | How a container is checked, which lifetime a service has, how it is registered and resolved, how a host ends, how settings are read and checked, log categories, HTTP clients and retries. |
| [Web services and Entity Framework Core](000-handbook/290-csharp-web.md) | How a web service in C# protects its endpoints, reads requests, answers and changes its contract, and how Entity Framework Core is used for contexts, queries, writes, conflicts and retries. |
| [PowerShell code](000-handbook/300-powershell-code.md) | How PowerShell code handles lists, output, conditions, paths, texts, errors, native programs, web calls, generated code and speed, each rule with its reason. |
| [PowerShell tests](000-handbook/310-powershell-tests.md) | What the Pester tests of the scripts cover, how a test file is built, and the rules for its names, examples, assertions, mocks and skipped tests. |
| [PowerShell pitfalls](000-handbook/320-powershell-pitfalls.md) | Where PowerShell gives a wrong result without an error, in values, lists, hashtables, errors, programs and files, and what to write instead. |
| [Shell scripts](000-handbook/330-shell.md) | How a Bash script and a Git hook are written - the version, strict mode, failures, exit codes, tests, variables, file names, output, comments, form and the checks. |
| [Workflows](000-handbook/340-workflows.md) | Rules for GitHub Actions - what starts a workflow, names, limits and waiting, the pins, permissions and secrets, values and scripts, caches, the runner and the choice of an action. |
| [SQL and databases](000-handbook/410-sql.md) | How SQL is written and run - names, parameters and transactions on every database, T-SQL and sqlcmd on SQL Server, migrations and the rights of a login, and SQLite. |
| [Containers](000-handbook/420-containers.md) | How a Dockerfile chooses, pins and builds its images, which user and rights a container gets, how a published image is kept up to date, and what a Compose file for users holds. |
| [Security in C#](000-handbook/460-csharp-security.md) | The types and calls with which C# code keeps the security rules - secrets in memory and in records, encryption, comparisons, named pipes, paths, sizes, enums, patterns, strict decoding and metrics. |
| [Unsafe code and native functions in C#](000-handbook/500-csharp-native-code.md) | When unsafe code is allowed, the limit for stackalloc, how long a method may use borrowed memory, and how a native function is declared and its error code read. |
| [Guides and the site](000-handbook/510-guides-and-the-site.md) | How the guides and the hand-written pages of the DocFX site differ from other documents, with their form, length, addresses, versions, links, alerts, tabs and code blocks. |

## Architecture

| Document | Summary |
|---|---|
| [Architecture overview](100-architecture/005-overview.md) | The three projects of AzzyBot, how it starts, its services, commands, database, music through Lavalink, encrypted values, scheduled jobs and the reasons for runtime choices. |

## Development

| Document | Summary |
|---|---|
| [Set up a development machine](200-development/005-setup.md) | Clone the repository, start a database and Lavalink, write the settings and run the bot, on the machine or in Docker. |
| [Build the documentation site](200-development/010-documentation-site.md) | Build the DocFX site from docs/site/ and the guides on this machine, and view it in a browser before a change is merged. |
| [Build and test](200-development/015-build-and-test.md) | The two build configurations and what each one changes, the commands that build the bot, what the tests cover and what to do when a build fails. |
| [Change the database](200-development/025-change-the-database.md) | Change an entity of the bot, write its migration with the tool of Entity Framework Core and check that existing data survives. |
| [Add a command](200-development/035-add-a-command.md) | Add a slash command to a group of the bot with its checks and texts, register a new group and bring the lists that name commands up to date. |

## Guides

| Document | Summary |
|---|---|
| [API keys](300-guides/azuracast-api-keys.md) | Create the account and the API keys that AzzyBot uses on your AzuraCast instance, with the permissions that each key needs. |
| [Commands](300-guides/commands.md) | Every command of AzzyBot with what it does and who may run it, from now playing and song requests to the commands for DJs and admins. |
| [Install the bot](300-guides/install.md) | Run your own AzzyBot with Docker, from the bot account on Discord to the first start, bring it to a new version, choose another image and remove the bot again. |
| [Play music](300-guides/play-music.md) | Let AzzyBot play your station or a track in a voice channel, control the player, keep a message with the current song and find the bot among the listeners of your station. |
| [Set up your server](300-guides/set-up-your-server.md) | Accept the legal terms, name the admin role and channel of the bot, add your AzuraCast instance and its stations, and change or remove these settings later. |
| [Settings](300-guides/settings.md) | Every setting of your own AzzyBot, in the settings file and in the Compose file, with its default, and how to change the encryption key and the database password. |

## Reference

| Document | Summary |
|---|---|
| [Dependency review](400-reference/055-dependency-review.md) | This repository's facts for the dependency release review, namely what the review covers, where versions are pinned, what the repository lacks and the known workarounds. |

## Operations

| Document | Summary |
|---|---|
| [CI and the workflows](500-operations/005-ci.md) | The checks that gate main, what this project adds to the local check, and every workflow with its trigger, its jobs and its permissions, the pinned actions and Dependabot. |
| [The checks of the texts](500-operations/010-text-checks.md) | The rules, parameters and exit codes of the conventions check and of the checks of the pull request text, and the configuration of a project for every check. |
| [The check of the PowerShell scripts](500-operations/020-powershell-check.md) | What Test-PowerShell.ps1 checks and formats, its parameters and exit codes, our own rules, the pinned modules and the rules that are off. |
| [Releases](500-operations/025-releases.md) | The version scheme, and how a release of AzzyBot is published and checked, how a failed run is repeated and how a fix reaches a release branch. |
| [The local check](500-operations/030-local-check.md) | The parameters, parts and steps of Invoke-LocalCheck.ps1, the project module, the choice of the parts, the stamp, the push, the commit status and the folders. |
| [Review a dependency bump](500-operations/035-review-a-dependency-bump.md) | The commands and steps of this repository for the review of a release of a dependency, from the release notes to the validation beyond the local check. |
| [The .NET steps of the local check](500-operations/040-dotnet-local-check.md) | The ready-made steps that restore, build, test and measure the coverage of a .NET solution in the local check, their parameters, and how a script reads a property of MSBuild. |
| [Images](500-operations/045-images.md) | Where the container images of the bot are published, which tags they get, what the image workflows and the weekly build do and what keeps an older release from moving a tag back. |
| [The hooks](500-operations/050-hooks.md) | What the Git hooks pre-commit and commit-msg and the hook of a coding agent refuse, what a computer needs for them, how they are switched on, and where the checks of a project go. |
| [Labels of AzzyBot](500-operations/055-labels.md) | The labels for the parts of the bot and the further labels of this repository, with what each one is for and who applies it. |
| [CodeQL](500-operations/060-codeql.md) | The workflow and the local step that analyse the C# code and the workflows with CodeQL, the pinned packs, and the filter for results that are no findings. |
| [Third-party notices](500-operations/070-third-party-notices.md) | When New-ThirdPartyNotice.ps1 runs, its parameters and exit codes, where the licence text of a package comes from and how to add a missing one. |
| [The script tests on Linux](500-operations/080-script-tests-on-linux.md) | What the step Script tests on Linux runs in its container, what it needs, sees and keeps, and how Invoke-ScriptTest.ps1 runs the script tests by hand. |
| [The choice of the script tests](500-operations/090-choice-of-the-script-tests.md) | Which folders of tests/scripts a run of the local check takes, what the test graph reads, and how the tests run. |
| [The repeat of the local check](500-operations/100-repeat-of-the-local-check.md) | Which results of earlier runs the local check keeps on a branch, what runs again, when everything runs, and the file that holds the results. |
| [The form of a workflow](500-operations/110-form-of-a-workflow.md) | What the step Workflow form of the local check refuses in a workflow and in an action of the repository, each with its reason, and how a comment waives a rule. |
| [The pins of the actions](500-operations/120-pins-of-the-actions.md) | What the local check and Test-WorkflowPin.ps1 ask GitHub about each pinned action, what each finding means, and the exception for an advisory without a fix. |
| [The documentation check](500-operations/160-documentation-check.md) | The parameters, rules and notices of Test-Documentation.ps1, the links into neighbouring repositories, the files that it treats differently, the waiver for a line and the markers of the index. |
| [The pinned tools](500-operations/170-pinned-tools.md) | What the pin of a tool holds, in which file it stands, where the local check takes the tool from, and what to look at when a pin moves. |
| [The documentation site](500-operations/180-documentation-site.md) | The files and settings of the DocFX site, its icon, its steps in the local check with the project module, the workflows that publish it, and the tests that compile the C# blocks of a library. |
| [Publish the documentation site](500-operations/190-publish-the-documentation-site.md) | What the owner sets once on GitHub and at the DNS provider before the first publication of the documentation site, in order, and how to publish the site again by hand. |
| [The spelling check](500-operations/200-spelling-check.md) | What Test-BritishSpelling.ps1 reads, its parameters and its word list, the names that it leaves out, and how a file, a word or a line gets an exception. |

## Templates

| Document | Summary |
|---|---|
| [Architecture](900-templates/architecture.md) | Template for a new architecture page. |
| [Guide](900-templates/guide.md) | Template for a new guide page. |
| [Knowledge](900-templates/knowledge.md) | Template for a new knowledge page. |
| [Reference](900-templates/reference.md) | Template for a new reference page. |
| [Rules](900-templates/rules.md) | Template for a new rules page. |
| [Runbook](900-templates/runbook.md) | Template for a new runbook page. |

## Site

| Document | Summary |
|---|---|
| [AzzyBot](site/index.md) | The home page of the documentation site, which says what AzzyBot is and leads to the guides. |
<!-- docs-index:end -->
