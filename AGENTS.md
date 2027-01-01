# AzzyBot

AzzyBot is a public Discord bot that manages [AzuraCast](https://github.com/AzuraCast/AzuraCast) stations and plays music in voice channels.
It is written in C# on .NET 11 with DSharpPlus, Lavalink4NET and Entity Framework Core on PostgreSQL, and released as container images.
The bot is in [src/](src), its scripts and their tests are in [scripts/](scripts) and [tests/](tests), and [the repository map](docs/000-handbook/005-repository-map.md) says where the rest lies.

## Source of truth

This is the guide for contributors and coding agents, and [CLAUDE.md](CLAUDE.md) and [.github/copilot-instructions.md](.github/copilot-instructions.md) only lead here.
When the code and a document disagree, trust the code and correct the document that owns the fact, and this file where it repeats it.

## Quick reference

Run every command from the root of the repository.

- Push with a plain `git push`: GitHub Actions runs the checks that the change needs on the pull request ([the gate](docs/500-operations/005-ci.md#the-gate-of-main)).
- Build both [configurations](docs/200-development/015-build-and-test.md#the-configurations) as the gate does: `pwsh scripts/Invoke-LocalCheck.ps1 -Part build`
- Run CodeQL, only when you want it: `pwsh scripts/Invoke-LocalCheck.ps1 -Part codeql`
- Once in each clone: `git config core.hooksPath .githooks`
- Restore: `dotnet restore AzzyBot.slnx --configfile Nuget.config`
- Build one configuration: `dotnet build AzzyBot.slnx -c Debug`
- [Test](docs/200-development/015-build-and-test.md#test) the bot and the analysers, after a build of the same configuration: `dotnet test --solution AzzyBot.slnx -c Debug`
- Test the scripts: `pwsh scripts/Invoke-ScriptTest.ps1`
- Run: `dotnet run` inside [src/AzzyBot.Bot](src/AzzyBot.Bot), after [the setup](docs/200-development/005-setup.md)
- Check the documents: `pwsh scripts/Test-Documentation.ps1`, with `-WriteIndex` to generate the index ([rules](docs/000-handbook/030-documentation.md)).

## Hard rules

- All `DSharpPlus*` packages move to the same nightly version together ([DSharpPlus](docs/000-handbook/145-code-rules-of-azzybot.md#dsharpplus)).
- No code, issue or pull request that an AI wrote goes to DSharpPlus ([DSharpPlus](docs/000-handbook/145-code-rules-of-azzybot.md#dsharpplus)).
- `StopAsync` of the Discord host never disconnects the client, because disposing it does ([start and stop](docs/000-handbook/145-code-rules-of-azzybot.md#start-and-stop)).
- A new command group is registered by hand, and a new or renamed command goes into every list that names commands ([commands](docs/000-handbook/145-code-rules-of-azzybot.md#commands)).
- The names of the settings and entity classes stay, because settings files of users and the database depend on them ([names](docs/000-handbook/145-code-rules-of-azzybot.md#names-that-others-depend-on)).
- [legal/](legal), [LICENSE](LICENSE) and the issue forms keep their names, because released bots link them ([names](docs/000-handbook/145-code-rules-of-azzybot.md#names-that-others-depend-on)).
- A type that is written as or read from JSON is listed in the source generator, and AzuraCast addresses and keys are stored encrypted ([data](docs/000-handbook/145-code-rules-of-azzybot.md#data)).
- A branch named `dev/...` publishes images, so other work gets another name ([branches](docs/000-handbook/145-code-rules-of-azzybot.md#branches)).
- No secret, key, host name or personal data in code, tests, logs or documents ([security](docs/000-handbook/080-security.md#secrets-and-identifiers)).
- A change of scope needs the owner's answer, and pushes, merges and releases follow the standing permission ([scope](docs/000-handbook/010-working-rules.md#scope-and-decisions), [reviews and merges](docs/000-handbook/010-working-rules.md#reviews-and-merges)).

## Review guidelines

No check enforces these, so every reviewer reports a breach ([code review](docs/000-handbook/060-code-review.md#review-guidelines)).

- A file does one job ([one job per file](docs/000-handbook/070-code-layout.md#one-job-per-file)).
- A comment says only what the code cannot ([comments](docs/000-handbook/050-writing-style.md#comments)).
- A resource that must be released before the code after it gets a block of its own ([resources](docs/000-handbook/070-code-layout.md#resources)).
- No code rebuilds what the framework, a package in use or this repository already offers ([framework first](docs/000-handbook/010-working-rules.md#framework-first)).
- A test finds a mistake that no other test finds ([only the tests that are needed](docs/000-handbook/070-code-layout.md#only-the-tests-that-are-needed)).
- A change keeps the settings files and the stored data of users working ([names](docs/000-handbook/145-code-rules-of-azzybot.md#names-that-others-depend-on)).
- A change that a user notices has a line in [CHANGELOG.md](CHANGELOG.md) ([projects and files](docs/000-handbook/145-code-rules-of-azzybot.md#projects-and-files)).

## Documentation map

The [documentation index](docs/README.md) lists every document, and the [handbook overview](docs/000-handbook/000-overview.md) says which page to read for which task.

Trust this guide for the conventions of the whole repository.
Search further when a task needs a detail of the implementation, an instruction looks out of date, or an error is not described.

## Agent skills

The [skills index](.agents/skills/README.md) lists the skills of this repository and what each one does.
