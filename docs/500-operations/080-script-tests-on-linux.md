---
title: The script tests on Linux
type: reference
summary: What the step Script tests on Linux runs in its container, what it needs, sees and keeps, and how Invoke-ScriptTest.ps1 runs the script tests by hand.
audience: [agent, human]
covers: [scripts/Invoke-ScriptTest.ps1, scripts/LocalCheckContainer.psm1, scripts/LocalCheckLinux.psm1]
last_reviewed: 2026-12-26
status: current
---

# The script tests on Linux

The step *Script tests on Linux* of [the local check](030-local-check.md) runs [scripts/Invoke-ScriptTest.ps1](../../scripts/Invoke-ScriptTest.ps1) for the test folders of both Pester steps, in a container of the image that [scripts/tool-pins.json](../../scripts/tool-pins.json) names.
It finds what fails only on Linux, such as a file name in other capital letters than on the disk.
A change that asks for test folders only through documents, `docs/*` and `*.md`, does not start it, because a text runs nothing that differs between the systems.
A script, a test, a setting or a list in the same change starts it for all folders of the change.
[A repeat](100-repeat-of-the-local-check.md#the-test-folders) takes only the folders that have no result on Linux yet, which can be others than those of the Pester steps.

## The container

[LocalCheckContainer.psm1](../../scripts/LocalCheckContainer.psm1) starts it, also for a step of another language, which then names its own image, volumes and command.

| Subject | Fact |
|---|---|
| Needs | Docker with Linux containers, and a network for the image and the downloads. Without Docker, without an answer of its daemon within a minute and after a failed download the step is skipped |
| Sees | The Git directory that the worktrees share, read-only. It clones the commit of `HEAD` from there, so the files have the line endings of Linux |
| Keeps | The pinned modules and tools, in the volumes `local-check-script-test-modules` and `local-check-script-test-tools` |
| Uses | At most 8 processors, with as many test files at once |
| Leaves | Nothing else: the container is removed, also after a stopped run |

Where Docker cannot run, the project allows the skip of the step in [its module](030-local-check.md#skipped-steps).

The pin of the image is changed by hand, and `docker buildx imagetools inspect <image>:<tag>` gives the digest that covers all its architectures.
The image needs each program that the script tests start, in a version that the repository accepts, because some of the tests build a project.

## The oldest PowerShell

The image has a newer PowerShell than the oldest one that the scripts support, and so has the machine of most people.
The step therefore runs the test files with the pin `oldest-powershell` of `scripts/tool-pins.json`, which finds what only a newer version offers.
The script does the same with `-OldestPowerShell`, and only on Linux, because the pin has no download for another system.

## Leaving the step out

A project can leave the step out for good, with the key `LeaveOut` of [its module](030-local-check.md#the-project-module) and a reason:

```powershell
LeaveOut = @{ 'Script tests on Linux' = '<what runs the same tests on Linux before a merge>' }
```

This is right only where the same tests must pass on Linux before every merge in another way, such as in a check that the main branch requires.
Otherwise a fault that shows only on Linux reaches the main branch.
The step then never starts a container, and it counts as [a skip that is allowed](030-local-check.md#skipped-steps): the table shows `SKIP` with the reason, and the stamp and the commit status name the step.
`MaySkip` is for a machine without Docker instead, because the step still runs wherever it can.

## A run by hand

The script runs by hand on any system, and without `-Folders` it takes all of them:

```bash
pwsh scripts/Invoke-ScriptTest.ps1 -Folders tests/scripts/<folder>,tests/scripts/<other folder>
```

It installs the pinned modules and the downloaded tools of `scripts/tool-pins.json` and of [the profiles](170-pinned-tools.md), and then runs the test files [as the local check does](090-choice-of-the-script-tests.md#how-the-tests-run).
