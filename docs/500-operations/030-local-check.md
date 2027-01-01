---
title: The local check
type: reference
summary: The parameters, parts and steps of Invoke-LocalCheck.ps1, the project module, the choice of the parts, the repeat, the stamp, the push, the commit status and the folders.
audience: [agent, human]
covers: [scripts/Invoke-LocalCheck.ps1, scripts/GitBase.psm1, scripts/GitOrigin.psm1, scripts/LocalCheckActionlint.psm1, scripts/LocalCheckCommon.psm1, scripts/LocalCheckDefinition.psm1, scripts/LocalCheckDocker.psm1, scripts/LocalCheckDockerfile.psm1, scripts/LocalCheckLineEnding.psm1, scripts/LocalCheckLocation.psm1, scripts/LocalCheckParts.psm1, scripts/LocalCheckPush.psm1, scripts/LocalCheckRepeat.psm1, scripts/LocalCheckResult.psm1, scripts/LocalCheckRun.psm1, scripts/LocalCheckStamp.psm1, scripts/LocalCheckStatus.psm1, scripts/LocalCheckSteps.psm1, scripts/LocalCheckStorage.psm1]
last_reviewed: 2027-01-01
status: current
---

# The local check

[scripts/Invoke-LocalCheck.ps1](../../scripts/Invoke-LocalCheck.ps1) runs the checks of the repository on the committed state, and with `-Push` it pushes the branch when they pass.
The general steps and the rules for a push are in these scripts, and [`scripts/LocalCheckProject.psm1`](../../scripts/LocalCheckProject.psm1) adds what [the project](#the-project-module) needs.

```bash
pwsh scripts/Invoke-LocalCheck.ps1 -Push
```

It needs git and PowerShell 7.6 or later.
`-PostStatus` and a change of [a pinned action](120-pins-of-the-actions.md) also need [gh](https://cli.github.com/) with a login.
It downloads [its other tools](170-pinned-tools.md).
It checks the repository that it lies in, and refuses to start from a folder of another one.
After an earlier run on the branch it [repeats only what is needed](#the-repeat).
Every step runs, also after a failure, and a table at the end shows each one as `PASS`, `FAIL` or `SKIP`.
A failed step prints the end of its log and the path of the whole log.
With the variable `CI`, which CI systems set, it prints up to 2,000 lines, because nobody can open the log there afterwards.

## The parameters

| Parameter | Meaning |
|---|---|
| `-Part` | The [parts](#the-parts) to run, `auto` by default. A list has no spaces, such as `-Part docs,shell`, because `pwsh -File` passes it as one string. A named part always runs |
| `-Base` | The branch that the pull request targets, `main` by default, and the change is measured against [the base](#the-base) that it names. For a layer of a stack it is the branch below |
| `-Strict` | A skipped step fails the run, also one that [may be skipped](#skipped-steps) |
| `-Full` | Keeps [no result of an earlier run](#the-repeat) |
| `-Push` | [Pushes](#the-push) the branch after a run that wrote a stamp |
| `-PostStatus` | Runs no step and [posts the commit status](#the-status). It takes no other parameter |

The exit code is 0 when no step failed.
It is 1 when one did, and when `-Push` or `-PostStatus` could not do its work.

## The parts

A part is a named set of steps:

| Part | Steps |
|---|---|
| None, so they always run | gitleaks, Documentation check, Documentation coverage, Line endings, Conventions check, British spelling, Clean working tree |
| `docs` | Documentation check tests |
| `workflows` | Workflow triggers, Workflow form, actionlint, zizmor, Workflow pins |
| `powershell` | PSScriptAnalyzer |
| `shell` | ShellCheck, Shell form, Executable bits |
| `dockerfiles` | Dockerfile check |
| `pester` | Pester |
| `hooks` | Git hook tests |
| `linux` | [Script tests on Linux](080-script-tests-on-linux.md) |

The project adds its own parts after these, for example one for its build.
A part brings the parts that it needs, and one that takes long can wait for its name.
Two names stand for several parts:

- `auto` stands for the parts that the change needs.
  `-Part auto,<name>` runs those and the part `<name>` of the project.
- `all` stands for every part that does not wait for its name.

The first line of a run names the parts that run and where they came from, and the next ones what [keeps its result](#the-repeat).

### The base

The change of a run is measured against the base, which follows from the branch `<Base>` that `-Base` names:

| The clone | The base |
|---|---|
| Has `origin/<Base>` | `origin/<Base>` |
| Has no remote at all | The local branch `<Base>`. On that branch itself a clean working tree holds no change, so every automatic part runs and the checks that compare with the base find nothing |
| Has a remote but no `origin/<Base>` | None, because the clone is incomplete. The checks that compare with the base are skipped, so the run writes no stamp |

Without a remote there is nothing to push to and no pull request, so `-Push` and `-PostStatus` refuse.
The scripts of the checks of the changed lines, the documentation coverage and the pull request text take `main` in the same way when nobody names a base.

### Which parts run

With `auto` each path that differs between the merge base with [the base](#the-base) and `HEAD` takes the parts of every rule that matches it:

| Path | Parts | Reason |
|---|---|---|
| `scripts/Invoke-LocalCheck.ps1`, `scripts/LocalCheck*.psm1` except `scripts/LocalCheckProject.psm1`, [.gitattributes](../../.gitattributes) | All, with every test folder | They can change the result of any step and any test |
| `scripts/LocalCheckProject.psm1`, [.gitignore](../../.gitignore) | All, with the test folders of [the test graph](090-choice-of-the-script-tests.md#the-test-graph) | They can change the result of any step, but only the tests that use the module or read the repository |
| `*.ps1`, `*.psm1`, `*.psd1` | `powershell` | PSScriptAnalyzer reads them |
| `*.sh`, `.githooks/*` | `shell` | ShellCheck and shfmt read them |
| [scripts/Test-Shell.ps1](../../scripts/Test-Shell.ps1), [scripts/ShellScriptRule.psm1](../../scripts/ShellScriptRule.psm1) | `shell` | The step Shell form runs them |
| `Dockerfile` and `*.Dockerfile` in any folder, `.dockerignore`, `*.dockerignore` | `dockerfiles` | Docker reads them |
| `scripts/*`, `tests/scripts/*`, [PSScriptAnalyzerSettings.psd1](../../PSScriptAnalyzerSettings.psd1) | `docs` or `pester`, for the folders of [the test graph](#the-test-graph) | Only a test that names the file reads it |
| `.githooks/*`, `.claude/hooks/*`, `tests/githooks/*`, and a script that a hook depends on | `hooks` | The hook runs it |
| [scripts/tool-pins.json](../../scripts/tool-pins.json), `scripts/tool-pins-*.json` | `workflows`, `powershell`, `shell`, with every test folder | They name the versions of the tools |
| `.github/workflows/*`, `.github/actions/*`, `.github/actionlint.*`, `.github/dependabot.yml`, [.github/zizmor.yml](../../.github/zizmor.yml) | `workflows` | The steps of the part read them <!-- conventions-check: allow link-first-mention - The file can be missing --> |
| Other files of [.github/](../../.github/), `docs/*`, `*.md`, `.gitleaks.toml`, `.gitleaksignore`, `.vscode/*`, `.devcontainer/*`, `.claude/*`, `.agents/*` | None | Only steps that always run read them, or a step whose part waits for its name |
| A path that a rule of the project matches | Those of that rule | It adds to the other rules of this table |
| A path without a rule | All, with every test folder | Nobody has said yet what reads it |

Every set of test folders that the change needs brings the part `linux` too, so a run without it does not cover the change.
The one exception is a set that only documents ask for, `docs/*` and `*.md`: [it runs without the container](080-script-tests-on-linux.md).
An empty change and a missing base need all parts too.
A pattern is matched with `-like`, which ignores the case and lets `*` span a `/`.
[A test](090-choice-of-the-script-tests.md#the-tests-of-the-project-files) fails when a tracked file has no rule, so a new kind of file gets one in the same change.

### The test graph

The steps Pester and Documentation check tests run only the folders of [tests/scripts/](../../tests/scripts/) that the change can reach.
[The choice of the script tests](090-choice-of-the-script-tests.md) says how the local check finds them and how they run.

### The repeat

After a run on a branch, also a failed one, the next run repeats only the parts and the test folders that did not pass or that the commits since then touch.
The steps without a part always run.
Such a run counts like a full one, and the table at the end shows a kept step with `kept from <commit>`.

- A result counts for 24 hours, because a step that asks the web can get another answer without a change of a file.
- Everything runs when the base, the check itself, one of its tools or a path without a rule changed, with uncommitted changes, on a detached `HEAD` and with the variable `CI`.
- A path whose rule lacks a part hides a fault of that part, so start from nothing with `-Full` when a kept result looks wrong.

## The general steps

| Step | Fails when |
|---|---|
| gitleaks | [gitleaks](https://github.com/gitleaks/gitleaks) finds a secret in a commit that `HEAD` reaches, or the clone is shallow, so that a part of the history is missing. The output never shows the secret. A reviewed finding goes into `.gitleaksignore`, with its reason above it |
| Documentation check | A Markdown file breaks a rule of the [documentation check](160-documentation-check.md). A [notice](160-documentation-check.md#the-notice-for-a-long-page) for a long page does not fail it, and the result counts them |
| Documentation coverage | The check itself cannot run. It lists the documents that the change should review, and the text of the pull request settles them |
| Documentation check tests, Pester | A test fails. The last lines name the failed tests, ten at most |
| Workflow triggers | A workflow starts by itself on an event that the project module does not allow it, or its `on` key has a form that the step cannot read. It reads a block, one event, and a list in brackets on one line |
| Workflow form | A workflow or an action of the repository breaks a rule of [the form of a workflow](110-form-of-a-workflow.md) |
| actionlint | [actionlint](https://github.com/rhysd/actionlint) or ShellCheck finds something in a workflow. ShellCheck reads the scripts of the steps with all its optional checks, and it leaves out a workflow with a block script of nearly 4 KiB or more (nearly 64 KiB on Linux), because [actionlint would wait for ever](https://github.com/rhysd/actionlint/issues/763), and the result names it. It reads a copy of the workflows in which the forms that it does not know yet are replaced: an action of this repository at `$/`, and the keys of steps that run side by side. The steps of a group with `parallel` move to the left there, so a message on one names another column. It also ignores the keys `queue` and `cache-mode` |
| zizmor | [zizmor](https://docs.zizmor.sh/) finds a mistake in the security of a workflow, an action or `.github/dependabot.yml`, or cannot read one of them. It asks nothing on the network. [What it looks for](110-form-of-a-workflow.md#what-zizmor-looks-for) says which of its audits are off, and how a comment waives a finding |
| Workflow pins | An action that the change pins anew has a wrong version or a known vulnerability, or GitHub gives no answer about it. [The page on the pins](120-pins-of-the-actions.md) says what it asks |
| Line endings | A tracked file has other line endings than `.gitattributes` says, in the repository or in the working copy. A file with `-text` and one without an attribute pass |
| Conventions check | A changed line breaks a rule of the [conventions check](010-text-checks.md#the-conventions-check) |
| British spelling | A changed file holds an American word that the [spelling check](010-text-checks.md#the-spelling-check) reports |
| PSScriptAnalyzer | The [check of the PowerShell scripts](020-powershell-check.md) finds something in a changed script, or in any when it cannot tell what changed |
| ShellCheck | [ShellCheck](https://www.shellcheck.net/) finds something in a `*.sh` file or a file of [.githooks/](../../.githooks/), with [all its optional checks](../000-handbook/330-shell.md#shellcheck). Settings of the machine do not count |
| Shell form | [shfmt](https://github.com/mvdan/sh) would format one of those files differently, or `scripts/Test-Shell.ps1` finds an `echo` or [a line that is too long](../000-handbook/330-shell.md#form). `scripts/Test-Shell.ps1 -Fix` corrects the form. The step leaves out the files of `shell.exclude` in the [configuration](010-text-checks.md#the-configuration) |
| Executable bits | One of those files is not executable in the index of Git, so it would not start on Linux, or a file whose name ends with `-common.sh` is, although other scripts only source it |
| Dockerfile check | [`docker build --check`](https://docs.docker.com/build/checks/) reports a warning or an error for a tracked `Dockerfile` or `<name>.Dockerfile`. It builds nothing, and the root of the repository is its context. It asks the registry for the syntax and the base images that the file names, so it needs Docker and a network. Without a Dockerfile it passes |
| Git hook tests | A test of [the hooks](050-hooks.md) fails |
| Script tests on Linux | A test fails in [the Linux container](080-script-tests-on-linux.md). It passes without a test folder, and on Linux itself, where the tests ran there already |
| Clean working tree | The run changed or left a file that `.gitignore` does not cover, also one that was changed before the run already |

### Skipped steps

A step is skipped when it cannot run here, for example when a tool cannot be downloaded or does not exist for the platform.
A skipped step is not a pass, so the run writes no stamp, pushes nothing and posts no status.

The project can allow the skip of a step of its own, with the reason in `MaySkip` of [its module](#the-project-module).
Of the general steps only *Script tests on Linux* can be allowed, with the key `MaySkip` of the module, because who changes a Dockerfile needs Docker anyway and every machine can run the others.
Such a run counts, and the table still shows the step as `SKIP`, with the reason.
The stamp and the commit status name the step, and the pull request has to name it too.

## The project module

`scripts/LocalCheckProject.psm1` belongs to the project and exports the function `Get-LocalCheckProject`.
A run without it stops, because it would pass without the build and the tests of the project.
The function returns a hashtable, and an unknown key or a name that does not exist stops the run:

| Key | Content |
|---|---|
| `Name` | The name of the repository, which starts the names of the log folders |
| `Part` | The parts in the order of a run, each with `Name` and optionally `Needs`, the parts that it brings, and `OnRequest = $true` for one that waits for its name |
| `Path` | The rules for the changed paths, each with `Pattern` and optionally `Exclude`, `Part` (names of parts without `OnRequest`, or `all`) and `Test` |
| `Step` | The steps in the order of a run, each with `Name`, `Action` and optionally `Part` and `MaySkip`. A step without a part always runs |
| `Trigger` | The events on which a workflow may start by itself, such as `@{ 'ci.yml' = 'push' }`. A start by hand or from another workflow is always allowed |
| `Publish` | The file names of the workflows that publish or deploy, such as `@('release.yml')`. They [may use no cache](110-form-of-a-workflow.md) |
| `GitleaksConfiguration` | The configuration of gitleaks when it is not `.gitleaks.toml` in the root |
| `MaySkip` | A general step that may be [skipped](#skipped-steps), with the reason, as in `@{ 'Script tests on Linux' = '<reason>' }`. No other general step can stand there |
| `LeaveOut` | The same step with a reason [never to run it](080-script-tests-on-linux.md#leaving-the-step-out) |

`Test` of a path rule is `Graph` for the folders of the test graph, `All` for every folder, `None` for no folder, or folders such as `tests/scripts/Version`.
A rule whose parts run Pester folders takes `All` when it names none, because the step would pass without a test.

`Action` is a script block that takes the context and the path of the log and returns `New-StepResult`:

```powershell
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')

function Get-LocalCheckProject
{
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Context', Justification = 'Every action declares both parameters, 2026-12-24')]
    [OutputType([hashtable])]
    [CmdletBinding()]
    param()

    return @{
        Name = 'sample'
        Part = @(@{ Name = 'build' }, @{ Name = 'package'; Needs = 'build' })
        Path = @(@{ Pattern = 'src/*'; Part = 'build' })
        Step = @(
            @{ Name = 'Build'; Part = 'build'; Action = { param($Context, $Log) Invoke-CommandStep $Log pwsh @('-NoProfile', '-NonInteractive', '-File', 'scripts/Build.ps1') } }
        )
    }
}
```

| Function | Job |
|---|---|
| `New-StepResult` | The result: `PASS`, `FAIL` or `SKIP` with a detail for the table |
| `Invoke-CommandStep` | Runs a program with its output in the log and returns `PASS` or `FAIL` by its exit code |
| `Invoke-Logged` | Runs a program with its output in the log and returns the exit code |
| `Install-PinnedTool` of [LocalCheckTools.psm1](../../scripts/LocalCheckTools.psm1) | The path of a [pinned tool](170-pinned-tools.md), downloaded when it is missing |

The first three are in [LocalCheckCommon.psm1](../../scripts/LocalCheckCommon.psm1).
The context has the properties `Root`, `Base`, `Part`, `Step`, `StepName`, `LogDirectory`, `RunStart`, `Pester`, `Covered`, `Kept` and `Definition`.
`Part` and `Step` hold what runs, and `Covered` also what [keeps its result](#the-repeat).
A step runs from the root of the repository.
An action returns exactly one result with the status `PASS`, `FAIL` or `SKIP`.
A step with no result, several of them or another status has failed, and so has one that leaves its action with `break` or `continue`.
An `exit` in an action ends the whole run, which then has failed.
So does a cancelled run, by Ctrl+C or by the time limit of a job, and its last line says that it was cancelled.
One that throws has failed, but a `NotSupportedException` or a `WebException` means that it was skipped.
A regular expression in an action that sets no limit of its own has one second, [as everywhere in the run](../000-handbook/300-powershell-code.md#web-calls-and-security), and throws after that.
Every action declares both parameters, so `Get-LocalCheckProject` suppresses `PSReviewUnusedParameter` for `Context` when an action does not read it.

## The stamp

A run deletes the stamp of `HEAD` first, and again when it fails.
It writes a new one when every step of its parts passed or was allowed to be skipped, in this run or in [an earlier one whose result it keeps](#the-repeat), the working tree was clean before and after, and `HEAD` did not move.

| Subject | Fact |
|---|---|
| Place | `local-check/<commit>.json` in the Git directory, which all worktrees of a clone share. The newest 50 stay |
| Content | `tree`, `head`, `base`, `parts`, `pester`, `skipped`, `kept`, `passedAt` and `steps`. `kept` names each part and test folder with the result of an earlier run, and its commit |
| Parts that do not cover the change | The run writes the stamp and says what is missing |
| A file without one of the keys | It is no stamp |

## The push

| Subject | Fact |
|---|---|
| What | The checked commit to the branch of the same name on `origin`, with its upstream, after a run that wrote the stamp itself. A later commit stays here |
| The lease | The push replaces the branch only while it is at the commit that `origin/<branch>` had in this clone when the run started. A branch after a rebase is pushed, and one that someone else pushed to is not |
| Refused before the first step | A repository without a remote, a detached `HEAD`, the branch of `-Base`, the default branch of `origin`, an `origin` that does not answer, and a branch where `origin/<branch>` is at a commit that this branch never held, by its reflog |
| Refused after the run | Another branch than at the start, and a push that git rejects. The stamp stays |
| Login | Git never asks for a password, so a missing HTTPS login fails at once, although ssh still asks for the passphrase of a key |

A commit that this branch never held came from someone else or from another clone, and a fetch brought it here.
Look at it with `git log HEAD..origin/<branch>`, take it over with a rebase or a merge, and run the check again.

## The status

A repository whose gate is the local check needs its result on GitHub.
Open the pull request after the push, then run:

```bash
pwsh scripts/Invoke-LocalCheck.ps1 -PostStatus
```

It posts the commit status `local-check` on the head of the pull request with [gh](https://cli.github.com/).
The description names the time, the base, the skipped steps, the parts with a result of an earlier run and all parts.
It posts nothing, and says why, in these cases:

- The repository has no remote, or `origin` is not on GitHub.
- `gh` is not installed, or a call of `git` or `gh` fails, for example without a login.
- `HEAD` is detached.
- The working tree is not clean, or `HEAD` has no stamp.
- The branch has no open pull request or several, or the head is another commit.
- The run compared the change with another branch than the base of the pull request, or it did not cover that change.
- A check of [the title, the text or the commits](010-text-checks.md#the-checks-of-the-pull-request-text) fails.

A new commit needs a new run, which [repeats only what is needed](#the-repeat), and a new status.
After a change of the text alone, only `-PostStatus` runs again.

## The folders

| What | Without `LOCAL_CHECK_ROOT` | With it |
|---|---|---|
| Logs | `local-check-<name>-<time>-<random>` in the temporary folder | `logs/<name>-<time>-<random>` |
| Tools | `%LOCALAPPDATA%\local-check\tools` on Windows, `~/.cache/local-check/tools` elsewhere | `tools` |
| Large temporary files | The temporary folder | `work` |

The variable names an absolute path, for example to spare the system drive.
A value that is not absolute, is not writable or holds one of the wildcard characters `*`, `?`, `[` and `]` stops the run.
The checkouts on a machine share these folders, so each tool is there once.
Below `LOCAL_CHECK_ROOT` the newest 20 log folders of `<name>` stay, and those of the last day.
