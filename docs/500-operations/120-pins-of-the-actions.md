---
title: The pins of the actions
type: reference
summary: What the local check and Test-WorkflowPin.ps1 ask GitHub about each pinned action, what each finding means, and the exception for an advisory without a fix.
audience: [agent, human]
covers: [scripts/WorkflowPin.psm1, scripts/Test-WorkflowPin.ps1]
last_reviewed: 2026-12-25
status: current
---

# The pins of the actions

An action is pinned to a commit with its version in a comment, as the page *Workflows* of the handbook says.
Nothing on the machine can say whether the two belong together, so these checks ask GitHub:

| Check | Which pins |
|---|---|
| The step *Workflow pins* of [the local check](030-local-check.md) | Those that the change brings: another commit or another version than at the merge base with [the base](030-local-check.md#the-base), wherever they stand. A pin that only moves asks nothing |
| `pwsh scripts/Test-WorkflowPin.ps1` | All of them. Run it to learn whether an advisory has come up since a pin was made, because GitHub sends no alert for an action that is pinned to a commit |

Both read the workflows and actions of every folder [.github](../../.github/), and they leave out the pins of the repository itself.
They need [gh](https://cli.github.com/) with a login and the network.
In a workflow, the step that runs the local check gets the token of the run as `GH_TOKEN: ${{ github.token }}` in its `env`, and `contents: read` is enough.
Without an answer they fail, because a pin that nobody could check is not a checked one.
The exit code of the script is 0 without a finding, 1 with one, and 2 when it could not run.

## The findings

| Finding | What to do |
|---|---|
| The action has no such tag | Write the version as the tag has it, with or without the `v` |
| The tag is another commit | Take the commit that the finding names, after a look at its changes, or name the version that the pin really is |
| The branch is not the default one, or the commit is not on it | Pin a commit of the default branch. A commit that only a fork has ends here too |
| The action has releases | Pin a release and name its tag. A branch stands only for an action without releases |
| The version has an advisory | Take a version in which it is fixed. For a branch, every advisory of the action counts, because it has no version to compare |

## An advisory without a fix

<!-- conventions-check: allow link-first-mention - The file can be missing -->
An advisory that has no fixed version, or that does not concern the way in which the action is used, gets an exception in `scripts/checks.json`:

```json
{
  "workflowPins": {
    "advisories": [
      {
        "address": "https://github.com/advisories/GHSA-xxxx-xxxx-xxxx",
        "reason": "No fixed version yet, and the job has no secret",
        "date": "2026-12-25"
      }
    ]
  }
}
```

It holds for this advisory alone, so the next one is still reported.
`Test-WorkflowPin.ps1` reports an exception that no pin needs any more, and then it is deleted.
