---
title: The hooks
type: reference
summary: What the Git hooks pre-commit and commit-msg and the hook of a coding agent refuse, what a computer needs for them, how they are switched on, and where the checks of a project go.
audience: [agent, human]
covers: [.githooks/pre-commit, .githooks/commit-msg, .claude/hooks/refuse-check-bypass.sh, scripts/Test-CommitMessage.ps1, scripts/CommitMessageCheck.psm1]
last_reviewed: 2027-01-01
status: current
---

# The hooks

The hooks stop a mistake at the moment when it is made, before [the local check](030-local-check.md) finds it.

| Hook | Runs | Refuses |
|---|---|---|
| [pre-commit](#the-pre-commit-hook) | Before a commit | A finding of the conventions check or of the documentation check |
| [commit-msg](#the-commit-msg-hook) | When a commit has its message | An AI tool as an author, and in some projects a commit without the documents that cover its files |
| [refuse-check-bypass.sh](#the-hook-of-a-coding-agent) | Before a shell command of a coding agent | A command that gets past the Git hooks |

After [the setup of the computer](#what-a-computer-needs) the two hooks of Git are switched on once in each clone:

```bash
git config core.hooksPath .githooks
```

[tests/githooks/test.sh](../../tests/githooks/test.sh) tests all of them, and the step *Git hook tests* of the local check runs it.

## What a computer needs

A hook that cannot start stops every commit, and the hook of a coding agent then lets every command pass.
So each computer needs these programs once:

| Program | Where it comes from |
|---|---|
| [PowerShell](https://learn.microsoft.com/powershell/) 7.6 or later | Its installer or a package manager |
| [Bash](https://www.gnu.org/software/bash/) 4.4 or later, as the first `bash` on the `PATH` | Linux has it. On Windows [Git for Windows](https://gitforwindows.org/) brings it. macOS has only version 3.2, so install the one of [Homebrew](https://brew.sh/) with `brew install bash` |

`bash -c 'printf "%s\n" "${BASH_VERSION}"'` prints the version that a hook gets.
With an older one the hook stops with `inherit_errexit: invalid shell option name`.

**[GitHub Desktop](https://desktop.github.com/) on Windows needs one more step.**
The Git inside it has no `bash`, so Windows starts the one of [WSL](https://learn.microsoft.com/windows/wsl/), and the commit is refused with `execvpe(/bin/bash) failed`.
Put the `bin` folder of Git for Windows, usually `C:\Program Files\Git\bin`, in front of `C:\Windows\System32` in the `Path` of the system, and start GitHub Desktop again.
The `Path` of the user is not enough, because Windows reads it after the one of the system.

## The pre-commit hook

[.githooks/pre-commit](../../.githooks/pre-commit) runs the [conventions check](010-text-checks.md#the-conventions-check) over the staged lines, and the [documentation check](160-documentation-check.md) when a Markdown file is staged.
It refuses the commit while one of them has findings.
A file that [.gitignore](../../.gitignore) covers and that somebody adds with `git add --force` is staged like every other one, so both checks read it too.
A merge, a cherry-pick and a revert are not checked, because their lines were checked before.

## The commit-msg hook

[.githooks/commit-msg](../../.githooks/commit-msg) runs [scripts/Test-CommitMessage.ps1](../../scripts/Test-CommitMessage.ps1) and refuses two things:

| Finding | Checked | What settles it |
|---|---|---|
| The message names an AI tool as an author or links its session ([attribution](../000-handbook/040-commits-and-prs.md#attribution)) | Always | Remove the line |
| A staged file is in the `covers` of a document that is not in the commit, or a staged document has its old `last_reviewed` ([after every change](../000-handbook/030-documentation.md#after-every-change)) | With `documentation.commit` in the [configuration](010-text-checks.md#the-configuration), and not in a merge, a cherry-pick or a revert | Review the document, set the date and stage it, or give the reason in the message |

The reason has the same form as in a pull request.
`Documentation: none needed - <reason>` waives every finding about documents, and `Documentation: not reviewed - <reason>` only the old date of a changed document.

A project without pull requests needs `documentation.commit`, because no later check asks for the documents.
With pull requests the text of the pull request settles the documents for all its commits together, so there the project chooses.

The hook compares what is staged with `HEAD`, and changes in the working tree that are not staged do not count.
Git keeps the message of a refused commit in the file that the hook names.

## The checks of a project

A check that only this project needs stands in `.githooks/pre-commit-project` or `.githooks/commit-msg-project`.
Each is a [Bash script](../000-handbook/330-shell.md) that runs last and refuses the commit with any exit code but 0, and the second one gets the file with the message as its argument.

## The hook of a coding agent

[.claude/hooks/refuse-check-bypass.sh](../../.claude/hooks/refuse-check-bypass.sh) enforces the rule to [never go around a check](../000-handbook/010-working-rules.md#the-gate-and-the-push).
It reads each shell command that the agent wants to run and refuses these forms:

- `--no-verify` of `git commit`, `merge`, `push`, `rebase`, `am`, `pull`, `cherry-pick` and `revert`, and `-n` of `git commit` and `git am`
- `git config` that removes `core.hooksPath` or points it to another folder than [.githooks](../../.githooks/)
- `git -c core.hooksPath=<value>` and the same setting through the environment variables `GIT_CONFIG*`

It also reads the command inside `bash -c`, `pwsh -Command` and `eval`, the one in a command substitution such as `$(...)`, and the one after a program such as `env`, `nice`, `sudo`, `timeout` or `xargs`.
The value of an option such as `-m`, comments and here-documents do not count, so a commit message can name the options.
An option in quotes counts like one without them, because Git gets the same word.
The hook stops a shortcut and no attack, because it does not see a command that a script or a variable builds, or one that another program starts, such as `find -exec`.

<!-- conventions-check: allow link-first-mention - The file can be missing -->
It runs in [Claude Code](https://code.claude.com/docs/en/hooks) after the project has registered it in `.claude/settings.json`:

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash|PowerShell",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/refuse-check-bypass.sh\"",
            "timeout": 30
          }
        ]
      }
    ]
  }
}
```

A hook that fails while it judges a command refuses it with exit code 2 and the reason, because Claude Code runs the command after every other exit code.
A command runs unchecked when the hook takes longer than its `timeout`.
The hook needs less than a second, but a busy computer can stretch that to more than ten, so the limit is 30 seconds, and the tests hold the hook to 3 seconds of processor time for a long command.
That file belongs to the project, and a project with a stricter hook of its own leaves this one out.

## Related

- [Working rules](../000-handbook/010-working-rules.md)
- [The checks of the texts](010-text-checks.md)
- [The local check](030-local-check.md)
