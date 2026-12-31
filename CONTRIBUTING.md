# Contributing to AzzyBot

Thank you for wanting to help with AzzyBot, a Discord bot that manages AzuraCast stations and plays music.
This guide takes you from an idea to a merged pull request, one step at a time.
Each step links the page of the [handbook](docs/000-handbook/000-overview.md) that owns its rule and the reason for it, so you can read as much as you need.

Everyone who takes part follows the [code of conduct](CODE_OF_CONDUCT.md).

## Ways to help

| You want to | Do this |
|---|---|
| Get help | Ask on [Discord](https://discord.gg/8j6kRAJ5AY) or in the [discussions](https://github.com/Sella-GH/AzzyBot/discussions) |
| Report something that does not work | Fill in the [bug report](https://github.com/Sella-GH/AzzyBot/issues/new?template=10-bug-report.yml) |
| Suggest something new | Fill in the [feature request](https://github.com/Sella-GH/AzzyBot/issues/new?template=20-feature-request.yml) |
| Report a page that is wrong, missing or unclear | Fill in the [documentation form](https://github.com/Sella-GH/AzzyBot/issues/new?template=30-documentation.yml) |
| Report a vulnerability | Follow the [security policy](SECURITY.md), never a public issue |
| Change the code or the documents | Read on |

## Before you start

- **Pick or open an issue first.**
  The [open issues](https://github.com/Sella-GH/AzzyBot/issues) list the work that is planned.
  Say in the issue that you would like to take it.
  For anything beyond a small fix, wait for the maintainer's answer, because a change of scope needs one ([working rules](docs/000-handbook/010-working-rules.md#scope-and-decisions)).
- **Know what the project promises.**
  The [hard rules](AGENTS.md#hard-rules) list it in one line each.
- **A coding assistant** reads [AGENTS.md](AGENTS.md) before it starts.

## Set up once

1. Fork the repository and clone your fork.
2. Install the .NET SDK that [global.json](global.json) names, and [what the hooks and the checks need](docs/500-operations/050-hooks.md#what-a-computer-needs): PowerShell 7.6 and Bash 4.4, or newer.
3. Switch on the Git hooks of the repository, which check every commit:

   ```bash
   git config core.hooksPath .githooks
   ```

4. Build and test once, so you know that your machine is ready:

   ```bash
   dotnet restore AzzyBot.slnx --configfile Nuget.config
   dotnet build AzzyBot.slnx -c Debug
   dotnet test --solution AzzyBot.slnx -c Debug
   pwsh scripts/Invoke-ScriptTest.ps1
   ```

To run the bot itself, follow [the setup of a development machine](docs/200-development/005-setup.md).

## Make your change

1. Create a branch named after the task ([pull requests](docs/000-handbook/040-commits-and-prs.md#pull-requests)), and never one that starts with `dev/`, because such a branch publishes images:

   ```bash
   git checkout -b <area>/<issue>-<short-name>
   ```

2. Find the pages that apply to your change in the [handbook overview](docs/000-handbook/000-overview.md#what-to-read-for-which-task).
   The rules that are missed most often:

   - Search the framework, the packages in use and this repository before you write a helper ([framework first](docs/000-handbook/010-working-rules.md#framework-first)).
   - Write British English without em dashes, also in comments ([writing style](docs/000-handbook/050-writing-style.md)).
   - Put no key, password or real host name into code, tests, logs or documents ([security](docs/000-handbook/080-security.md#secrets-and-identifiers)).
   - A new or renamed command goes into every list that names commands ([commands](docs/000-handbook/145-code-rules-of-azzybot.md#commands)).
   - A change that a user notices gets a line in [CHANGELOG.md](CHANGELOG.md) ([projects and files](docs/000-handbook/145-code-rules-of-azzybot.md#projects-and-files)).

3. Prove your change.
   Add or change the [tests](docs/200-development/015-build-and-test.md#test) of the code or the script that you change.
   The tests reach no Discord and no AzuraCast, so also run the bot on your own server when you change what it does there.
4. Update the documents that describe what you changed ([the documentation pass](docs/000-handbook/030-documentation.md#after-every-change)).
5. Commit with a short imperative subject in British English of at most 72 characters.
   A commit names only human authors, so leave out every line that a coding assistant adds about itself ([attribution](docs/000-handbook/040-commits-and-prs.md#attribution)).

## Check and push

Push your branch with `git push`.
GitHub Actions runs the parts of the local check that your change needs on your pull request, and its result decides ([the gate](docs/500-operations/005-ci.md#the-gate-of-main)).

You find a mistake sooner when you run what is quick before the push:

- The Git hooks, which check every commit once they are switched on
- The [tests](docs/200-development/015-build-and-test.md#test) of the code that you changed
- `pwsh scripts/Test-Documentation.ps1` and `pwsh scripts/Test-BritishSpelling.ps1` for a change of the documents

## Open the pull request

1. Open the pull request against `main`, fill in the sections of the template and delete *Call-outs* when nothing applies ([pull requests](docs/000-handbook/040-commits-and-prs.md#pull-requests)).
   Its title is written like a commit subject, because it becomes the subject of the one commit on `main`.
2. Wait for the checks and push a fix when one fails.
3. Answer every finding of the review: fix a real one, and say why a false one is false ([code review](docs/000-handbook/060-code-review.md)).
4. The maintainer reviews the change and merges it by squash.

## Where to find things

| You look for | Read |
|---|---|
| Every document of the repository | The [documentation index](docs/README.md) |
| Which rules apply to a change | The [handbook overview](docs/000-handbook/000-overview.md) |
| How the project works and why | The [architecture overview](docs/100-architecture/005-overview.md) |
| Where something lives in the code | The [repository map](docs/000-handbook/005-repository-map.md) |

## The licence of your contribution

Your contribution is released under the licence of the project, which is in [LICENSE](LICENSE).
