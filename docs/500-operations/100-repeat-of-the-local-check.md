---
title: The repeat of the local check
type: reference
summary: Which results of earlier runs the local check keeps on a branch, what runs again, when everything runs, and the file that holds the results.
audience: [agent, human]
covers: [scripts/LocalCheckRepeat.psm1, scripts/LocalCheckResult.psm1]
last_reviewed: 2026-12-27
status: current
---

# The repeat of the local check

After a run on a branch, the next run of [the local check](030-local-check.md) repeats only what did not pass and what the commits since then touch.
This happens by itself, after a failed run and after a passed one.
Such a run counts like a full one: it writes [the stamp](030-local-check.md#the-stamp), pushes and lets `-PostStatus` post the status.

The first lines of a run name the parts that run and those that keep their result, each with the commit on which it ran.
The table at the end shows the steps of a kept part too, with `kept from <commit>`.

## What runs again

The unit is the part, because the steps of a part build on each other.
A part runs again in these cases:

- One of its steps did not pass.
  A skip that [is allowed](030-local-check.md#skipped-steps) counts as passed here, except with `-Strict`.
- A file that changed since then needs the part, by [the rules for the paths](030-local-check.md#which-parts-run).
  A file of a part that it needs counts too, because the part works with what the other one makes.
- Another part that runs needs it.
- A part that it needs failed in the same run, because it may have worked with old files.
- `-Part` names it.
- Its result is older than 24 hours.

The steps without a part always run.

A changed file is one that differs between the commit of the last run and `HEAD`, so an amended commit works like a new one.
[LocalCheckRepeat.psm1](../../scripts/LocalCheckRepeat.psm1) asks the same rules that choose the parts of a change against the base.
A kept result is therefore as good as these rules: a path whose rule lacks a part hides a fault of that part.

### After a merge or a rebase

The branch keeps its results when it takes over a newer base, because the comparison of the two commits shows every file that came with it.
A file also counts as changed when the base changed it and the branch still differs from the base in it.
A step that reads only the files of the change, or compares them with the base, would otherwise miss it.
So a branch whose lower part was merged as one commit runs almost nothing again.

### The test folders

The parts `docs`, `pester` and `linux` run [folders of tests](090-choice-of-the-script-tests.md), and each folder keeps its result by itself:

- A failed folder runs again without the others.
  When a step cannot say which folder failed, all of its folders run again.
- A folder that passed on this system has not passed on Linux, so the two results are separate.
  After a skip of *Script tests on Linux*, its folders are still open and run with the next run.
- A folder whose tests read the repository runs again after every change of [scripts/](../../scripts/) or [tests/scripts/](../../tests/scripts/), because [the test graph](090-choice-of-the-script-tests.md#the-test-graph) does not know what they depend on.
- A folder that only a changed document asks for runs again on this system alone.
- With a test file directly in `tests/scripts/`, the folders of a run that takes all of them are not told apart, and all of them run again.

## When everything runs

Nothing is kept in these cases, and the run says which one it is:

| Case | Reason |
|---|---|
| `-Full` | Somebody wants a complete run |
| The branch has no results, or the file cannot be read | Nobody knows what passed |
| Another `-Base` | The change is another one |
| A changed path without a rule | Nobody has said yet what reads it |
| A change of `scripts/LocalCheck*`, [scripts/Invoke-LocalCheck.ps1](../../scripts/Invoke-LocalCheck.ps1) or a module that it uses, [scripts/Invoke-ScriptTest.ps1](../../scripts/Invoke-ScriptTest.ps1) or `scripts/tool-pins*.json` | The check itself or its tools can change every result |
| Another version of PowerShell, the system or a program that [LocalCheckResult.psm1](../../scripts/LocalCheckResult.psm1) asks for its version | A step may give another result |
| Uncommitted changes | No comparison of commits shows them |
| A detached `HEAD` | The results belong to a branch |
| The variable `CI` | A run in CI starts from nothing |

A named part runs whatever its result was, and `-Part all` names all of them.

## The age of a result

Some steps get another answer without a change of a file.
The restore of packages and the comparison of the pinned actions can report a hole that became known today, and the check of a Dockerfile asks a registry.
A result therefore counts for 24 hours, which is enough for the corrections of one change.
The time starts with the run in which the part really ran, so no chain of repeats carries a result on for longer.

A part that waits for its name is never kept, because no rule for the paths says when it has to run again.

## The file of the results

| Subject | Fact |
|---|---|
| Place | `local-check/results/<SHA-256 of the branch name>.json` in the Git directory, which all worktrees of a clone share. The newest 50 stay, and none of them counts as a stamp |
| Content | The branch, the base, the merge base, the last checked commit, the versions, and each part and test folder that passed, with its commit and its time |
| Written | After each run, also a failed one, when the working tree was clean before and after and neither `HEAD` nor the branch changed |
| Before the first step | The run takes back what it is about to replace, so an old pass does not outlive a run that was stopped or could not save its results. A file that cannot be deleted ends the run |
| A result that is kept twice | It keeps its first commit and its first time |
| A file that cannot be written | A warning, and the next run repeats more |

Delete the file, or run with `-Full`, to start from nothing.
