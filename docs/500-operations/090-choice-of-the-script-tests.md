---
title: The choice of the script tests
type: reference
summary: Which folders of tests/scripts a run of the local check takes, what the test graph reads, when a folder of checked files is left out, and how the tests run.
audience: [agent, human]
covers: [scripts/LocalCheckTestGraph.psm1, scripts/LocalCheckRecord.psm1, scripts/LocalCheckPester.psm1]
last_reviewed: 2026-12-27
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
- `scripts/LocalCheckProject.psm1` and a path outside the graph, such as `.gitignore`, also select every folder with a test that reads the repository around it.
- The folders of the documentation check and of the checks of the pull request text belong to the part `docs`, all others to `pester`.
- The folders bring [the run on Linux](080-script-tests-on-linux.md) too, unless only documents ask for them.
- A part `docs` or `pester` that is named runs all its folders, and it brings no run on Linux.
  A named `linux` takes the folders of the other parts of the run, so name it with one of those two, as in `-Part pester,linux`.
  A run whose `-Part` names `linux` and brings no folder is refused before its first step, because it would pass without a test.

A test fails on a string that hides the name of a script from the graph.
Where the string is only data, a comment on the line or the line above says so, and one for the whole file stands anywhere in it:

```powershell
# test-graph: allow-data - <reason>
# test-graph: allow-file - <reason>
```

A waiver without a reason or without a string that needs it fails too.
A string with a variable that ends in the extension of a file of `scripts/` fails too, because the graph cannot read it.
A file in a subfolder of `scripts/` counts here only when it is a PowerShell file, because a test names files of its own that are called the same, such as `MIT.txt` or `Directory.Build.props`.
For a test file in [the record of the checked files](#files-that-were-checked) only the other files of the record count, because it was checked beside them alone.
A project can therefore keep a `README.md` or a shell script in `scripts/`, although a shared test has a file of its own with that name or extension.
The guard does not see a name that is joined from several strings or found by listing a folder.

## Files that were checked

`scripts/checked-files.sha256` names files, each with the SHA-256 of its content before the path, and says that they were checked in this state.
A repository without this file runs every folder that the change needs.
With it, [LocalCheckRecord.psm1](../../scripts/LocalCheckRecord.psm1) leaves a needed folder out when all of these hold:

- Every file of the folder, and every file that they use in the test graph, has the content of its hash.
  LF and CRLF count as the same.
- None of these files is missing: neither a file of the folder nor one whose name they use.
- None of these files reads the repository around it, which a test does with `$Root`, with `$Scripts` outside `Join-Path` with a constant name, or with a path such as `../../../.github`.
- No path rule names the folder itself.

A changed file is tested again, and so is each folder that uses it, also when the file was deleted.
Every needed folder runs when the change has a path without a rule, or one that needs every folder and is not in the test graph, such as `.gitattributes`.
A part `docs` or `pester` that is named with `-Part` runs all its folders too.
The first line of a run says when it leaves folders out.

Do not edit a hash by hand, because the tests of a file with a wrong claim do not run.

## How the tests run

Each `*.Tests.ps1` file runs in a `pwsh` of its own, at most 8 at once and at most a third of the logical processors.
Files without a time start first, then the slowest of the last run.
The times are in `local-check/times/pester.json` in the Git directory that all worktrees share.
The run switches off the assertions of the old form, such as `Should -Be`, so a test that uses one fails.
A file also fails when it ends without a result, runs no test without saying that its list may be empty, or takes over ten minutes, which kills its processes.
