---
title: CodeQL
type: reference
summary: The workflow and the local step that analyse the C# code and the workflows with CodeQL, the pinned packs, and the filter for results that are no findings.
audience: [agent, human]
covers: [.github/codeql/**, .github/workflows/codeql*.yml, scripts/LocalCheckCodeQL.psm1, scripts/SarifFilter.psm1]
last_reviewed: 2027-01-02
status: current
---

# CodeQL

[CodeQL](https://codeql.github.com/docs/) searches the C# code and the workflows for security and quality problems.
The workflow [codeql-analysis.yml](../../.github/workflows/codeql-analysis.yml) runs it on GitHub, and the part `codeql` of [the local check](030-local-check.md) runs the same analysis on a machine, for a change that touches security or to look at a result of the workflow.

## The workflow for one analysis

`codeql-analysis.yml` has the steps of one analysis, and the project does not change it.
A workflow of the project calls it once for each language and system, and says when it starts and how the code is built.
One workflow can hold all calls, such as `codeql.yml`, or each language has its own, such as `codeql-<language>.yml`, which then starts only after a change of its files.

| Input | Meaning |
|---|---|
| `language` | The language, as CodeQL names it. With `csharp` the SDK of `global.json` is installed | <!-- conventions-check: allow link-first-mention - The file can be missing -->
| `category` | The name under which GitHub keeps the alerts, such as `/language:csharp`. Two analyses of one language need two names |
| `queries` | The query suite. Without it CodeQL takes the default one of the language |
| `runner`, `timeout-minutes` | The label of the runner and the time limit in minutes, by default `ubuntu-latest`, because `ubuntu-slim` is too slow and stops too early, and 60 |
| `prepare` | The commands for Bash before the analysis starts, such as the install of a workload |
| `build` | The commands for Bash that [compile everything again](#what-both-run). Without them CodeQL reads the code without a build |
| `filter` | [The filter](#the-filter). Without it every result is uploaded |

What the caller has to say itself:

- **`security-events: write` at each job that calls,** because GitHub otherwise does not start the run: a called workflow gets no more than its caller has.
- **`cache-mode` at the top,** because [a called workflow names none](../000-handbook/340-workflows.md#caches).
  It is `write` when only a schedule or a person starts the workflow, and `read` when a pull request does, because a stranger can open one.
- **The name of its file and each `category` stay,** because GitHub knows the alerts by them: after a change it closes them and opens them again, also those that somebody dismissed.

A complete caller that analyses the workflows and the C# code:

```yaml
name: CodeQL

on:
  schedule:
    - cron: '23 4 * * 1'
  workflow_dispatch:

permissions:
  contents: read

cache-mode: write

concurrency:
  group: codeql-${{ github.ref }}
  cancel-in-progress: true

jobs:
  actions:
    name: Workflows
    permissions:
      contents: read
      security-events: write # uploads the results of the analysis
    uses: $/.github/workflows/codeql-analysis.yml
    with:
      language: actions
      category: /language:actions

  csharp:
    name: C# code
    permissions:
      contents: read
      security-events: write # uploads the results of the analysis
    uses: $/.github/workflows/codeql-analysis.yml
    with:
      language: csharp
      category: /language:csharp
      queries: security-and-quality
      build: dotnet build Sample.slnx -c Release --no-incremental
      filter: .github/codeql/sarif-filter.txt
```

In a private repository the job is skipped, because code scanning there needs a paid licence.

## What both run

| Subject | Fact |
|---|---|
| Queries for C# | The suite `security-and-quality` and the packs of [codeql-config.yml](../../.github/codeql/codeql-config.yml) |
| Threat model | `local`, so files, arguments and the environment count as outside input, not only the network |
| Queries for the workflows | The default suite of the language `actions` |
| Build | The project names the command. It has to compile every project again, because CodeQL sees only what the compiler reads meanwhile |
| Results for C# | They pass through [the filter](#the-filter), and those of the workflows do not |

- The workflow uploads the results that the filter keeps, and an alert appears under the *Security* tab.
- A workflow of a new project does not start on a pull request, because its upload needs a write permission ([workflows](../000-handbook/340-workflows.md#what-starts-a-workflow)).
- GitHub switches a schedule off in a public repository after 60 days without activity, and *Enable workflow* on the page of the workflow switches it on again.

## The local step

`Invoke-CodeQLStep` of [LocalCheckCodeQL.psm1](../../scripts/LocalCheckCodeQL.psm1) is a step for [the project module](030-local-check.md#the-project-module), in a part that waits for its name:

```powershell
Part = @(@{ Name = 'codeql'; OnRequest = $true })
Step = @(
    @{ Name = 'CodeQL'; Part = 'codeql'; Action = { param($Context, $Log) Invoke-CodeQLStep $Context $Log -BuildCommand 'dotnet build <solution> -c Release --no-incremental' } }
)
```

```bash
pwsh scripts/Invoke-LocalCheck.ps1 -Part codeql
```

| Subject | Fact |
|---|---|
| Fails when | The filter keeps a result, an entry of the filter removed another number of results than its count, a pack has no version, or a command of CodeQL fails |
| Skipped when | The platform has no pinned download, which is Windows on Arm, or a download fails |
| The log | The number of results for each rule, the first 20 results, and what each entry with a count removed |
| The SARIF files | In the folder `codeql-sarif` of the log folder |
| The databases | In [the folder for large temporary files](030-local-check.md#the-folders), and the step deletes them |
| The space | About 1.3 GB for the unpacked bundle, which the first run downloads |
| Windows | CodeQL reads the workflows with a script in Windows PowerShell, which forbids scripts by default. The step allows them for that call alone. A policy of Group Policy still wins, and the step then fails with `database create for actions failed` |

## The pins

| What | Where | How it moves |
|---|---|---|
| The action | The commit in `codeql-analysis.yml` | With the next version of this file, so Dependabot leaves the file out |
| The bundle of the local step | The entry `codeql` in `scripts/tool-pins-project.json` | `pwsh scripts/Update-ToolPin.ps1 -Tool codeql`, after the action, because it takes the version that the action uses by default |
| The packs | [codeql-config.yml](../../.github/codeql/codeql-config.yml) | By hand, all three to the same version, because Dependabot does not know them |

## The filter

`.github/codeql/sarif-filter.txt` lists the results that are no findings, in the syntax of [filter-sarif](https://github.com/advanced-security/filter-sarif):

| Part of a line | Meaning |
|---|---|
| `-` or `+` at the start | Remove or keep the results that match. The last line that matches decides, and a result that no line matches stays |
| `<file glob>` | The path of the file from the root |
| `:<rule glob>` | The rule. Without it the line holds for every rule |
| ` =<count>` at the end | The number of results that the line removes |
| `#` at the start | A comment |

The local step fails when a count does not hold, so a later result of the same rule in the same file does not pass unseen.
The local step also fails on a result that somebody dismissed on GitHub, because it does not ask GitHub, so such a result needs an entry here too.
The workflow filters with the same script and does not compare the counts, because a run that fails there would upload no result at all.

1. **Correct a real finding in the code,** and never list it to get a green run.
   The same holds for a result that a change of the code removes without making the code worse.
2. **List a result only when the query cannot follow the code, or when the code does on purpose what the rule warns about.**
   An example is an object that a method hands to its caller, which then releases it.
3. **Give each entry a comment line with its reason and its date, and a count,** and name it in the description of the pull request, so the review decides whether it is a false positive.
   Build output is the exception from the count, because its number of results changes with every build.
4. **Lower a count that is too high,** or delete the entry when it removes nothing.
   A count that is too low means a new result.
   The log lists it under *Removed by*, so judge it there before you raise the count.
