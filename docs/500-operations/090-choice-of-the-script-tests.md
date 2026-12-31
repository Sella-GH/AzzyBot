---
title: The choice of the script tests
type: reference
summary: Which folders of tests/scripts a run of the local check takes, what the test graph reads, and how the tests run.
audience: [agent, human]
covers: [scripts/LocalCheckTestGraph.psm1, scripts/LocalCheckPester.psm1, tests/scripts/ProjectFiles/**]
last_reviewed: 2026-12-30
status: current
---

# The choice of the script tests

[The path rules of the local check](030-local-check.md#which-parts-run) say for each changed path whether it needs no test folder, every one, or those of the test graph.
After an earlier run on the branch, a folder can [keep its result](100-repeat-of-the-local-check.md#the-test-folders).

## The test graph

[LocalCheckTestGraph.psm1](../../scripts/LocalCheckTestGraph.psm1) finds them:

- A file depends on each file that it names in the arguments of `Import-Module`, `Import-ScriptModule`, `Join-Path` or a dot-source, directly or through other files.
- A name anywhere else is no dependency, so a test names each script that it reads, runs or imports in one of those forms.
- A script that does not parse selects every folder.
- [scripts/LocalCheckProject.psm1](../../scripts/LocalCheckProject.psm1) and a path outside the graph, such as [.gitignore](../../.gitignore), also select every folder with a test that reads the repository around it.
- The folders of the documentation check and of the checks of the pull request text belong to the part `docs`, all others to `pester`.
- The folders bring [the run on Linux](080-script-tests-on-linux.md) too, unless only documents ask for them.
- A part `docs` or `pester` that is named runs all its folders, and it brings no run on Linux.
  A named `linux` takes the folders of the other parts of the run, so name it with one of those two, as in `-Part pester,linux`.
  A run whose `-Part` names `linux` and brings no folder is refused before its first step, because it would pass without a test.

[A test](#the-tests-of-the-project-files) fails on a string that hides the name of a script from the graph.
Where the string is only data, a comment on the line or the line above says so, and one for the whole file stands anywhere in it:

```powershell
# test-graph: allow-data - <reason>
# test-graph: allow-file - <reason>
```

A waiver without a reason or without a string that needs it fails too.
A string with a variable that ends in the extension of a file of [scripts/](../../scripts/) fails too, because the graph cannot read it.
A file in a subfolder of `scripts/` counts here only when it is a PowerShell file, because a test names files of its own that are called the same, such as `MIT.txt` or `Directory.Build.props`.
The guard does not see a name that is joined from several strings or found by listing a folder.

## The tests of the project files

The folder [tests/scripts/ProjectFiles/](../../tests/scripts/ProjectFiles/) checks no script.
Its tests read the files of the project, because the local check works only when it knows them:

| Test | Finds |
|---|---|
| Each tracked path has a rule in [the project module](030-local-check.md#the-project-module) | A new file that would start every part of the local check |
| Each script and each test parses | A file with a syntax error, which would start every folder |
| No test hides the name of a script | A test that the graph would leave out after a change of that script |
| The SARIF filter reads without an error | A line of `.github/codeql/sarif-filter.txt` that is wrong, where the project has this file |

The first three run after a change of a path without a rule, of the project module, of a script that they use or of a PowerShell file of [tests/scripts/](../../tests/scripts/), and when a script does not parse.
A change of the filter starts its test only when a path rule of the project names this folder for it, because the general rules start no test for a file of [.github/](../../.github/).

## How the tests run

Each `*.Tests.ps1` file runs in a `pwsh` of its own, at most 8 at once and at most a third of the logical processors.
Files without a time start first, then the slowest of the last run.
The times are in `local-check/times/pester.json` in the Git directory that all worktrees share.
The run switches off the assertions of the old form, such as `Should -Be`, so a test that uses one fails.
A file also fails when it ends without a result, runs no test without saying that its list may be empty, or takes over ten minutes, which kills its processes.
