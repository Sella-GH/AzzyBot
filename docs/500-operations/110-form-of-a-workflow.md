---
title: The form of a workflow
type: reference
summary: What the step Workflow form of the local check refuses in a workflow and in an action of the repository, each with its reason, and how a comment waives a rule.
audience: [agent, human]
covers: [scripts/LocalCheckWorkflow*.psm1, scripts/LocalCheckZizmor.psm1, .github/zizmor.yml]
last_reviewed: 2026-12-26
status: current
---

# The form of a workflow

<!-- conventions-check: allow link-first-mention - The folder can be missing -->
The step *Workflow form* of [the local check](030-local-check.md) reads the files of `.github/workflows/` and every `action.yml` below `.github/actions/`:

| Rule | Refuses | Reason |
|---|---|---|
| `pin` | An action without a full commit SHA or without its version in a comment, and an image without a digest. The version is a release such as `# v1.2.3`, or `# main on 2026-12-24` for an action without releases. An action of this repository needs no version, and one at `$/` no pin | A tag can be moved to other code, and a SHA alone tells nobody which release it is |
| `secrets` | `secrets: inherit` | The caller does not see what it gives away |
| `credentials` | `actions/checkout` without `persist-credentials: false` | The token stays in the clone, where every later step can read it |
| `permissions` | A job without `permissions`, when the workflow has none either | The token gets the default permissions of the repository |
| `timeout` | A job on a runner without `timeout-minutes` | A stuck job runs for six hours |
| `concurrency` | A workflow without `concurrency`, unless other workflows can call it | An outdated run goes on beside the new one. In a called workflow the group of the caller holds, and only one that also starts by hand or has several callers needs its own, as the page *Workflows* of the handbook says |
| `own` | An action or a workflow of this repository at `./`. Write `$/` | `./` is whatever lies in the folder of the runner, and `$/` is the commit that runs |
| `queue` | A concurrency group that waits (`cancel-in-progress` is `false` or missing) without `queue: max` or `queue: single`, another value, and `queue: max` beside `cancel-in-progress: true` | Without the key the third run cancels the second one while it waits, and nobody decided that |
| `group` | Two workflows whose groups have the same name, whatever the capital letters. A name with `github.workflow` differs by itself | One would cancel the other |
| `name` | A workflow, an action or a job without `name` | The page of a run shows it |
| `event` | A start on `pull_request_target` or `workflow_run` | The code of a fork could reach a write permission and the secrets |
| `schedule` | A `cron` whose minute includes 0, such as `0` and `*/15` | GitHub delays or drops runs at the start of an hour |
| `write` | A write permission at the top of a workflow | It reaches every job |
| `reason` | A write permission of a job without a comment on its line | Nobody sees when it is no longer needed |
| `actor` | `github.actor` in an `if` | It is whoever acted last, and not the author of the pull request |
| `always` | `always()` at a step, and at a job without `needs` | The run goes on after somebody stopped it |
| `choice` | `<condition> && <value> \|\| <fallback>` as a value. Write `case()` | An empty value gives the fallback |
| `expression` | `${{ }}` inside a script | Its text becomes code |
| `echo` | `echo` in a step with Bash or `sh`, also in an action. Write `printf` | It reads some texts as options and backslashes in its own way, as in a [shell script](../000-handbook/330-shell.md) |
| `delimiter` | A line that opens a value of several lines in a script that writes to `GITHUB_OUTPUT` or `GITHUB_ENV` | The text behind the delimiter is read as further outputs |
| `environment` | A job on a runner that reads a stored secret without `environment`, and a stored secret in the `env` at the top | A secret of the repository is open to every job |
| `cache` | A job with a cache but no `cache-mode`, a value that GitHub does not know, a mode that writes in a workflow that a stranger can start, any mode but `none` in a called workflow, and a workflow of `Publish` without `cache-mode: none` at its top | Nobody signs or checks a cache |
| `parallel` | A wrong value of `background` or `wait-all`, a `wait` or `cancel` for no earlier step in the background, an `if` at a step that waits or cancels, a group `parallel` with another key or without steps, and any of these keys in an action | GitHub refuses the whole workflow then, and actionlint does not know these keys yet |
| `form` | A job or a step in braces, steps in brackets, an anchor at `uses`, and a line that the check cannot read | The check would miss what stands there |

A comment on the line or the line above waives a rule there, with its reason, and `allow-concurrency` stands anywhere in the file:

```yaml
# workflow-form: allow-credentials - the last step pushes a branch
```

In a value of several lines, such as a script, the comment can also stand on the line of the key or above it.
A comment that waives `reason` does not count as the reason itself, because it says nothing about what the job does.

The rule `echo` takes the shell that the step, the job or the workflow names, and otherwise PowerShell on a runner with `windows` in its label and Bash on every other.
A job that takes its runner from a matrix therefore names its shell, because the check cannot see that a step without one runs in PowerShell on Windows.

## What zizmor looks for

The step *zizmor* of the local check runs [zizmor](https://docs.zizmor.sh/audits/) with its normal setting, because the form alone does not show every way in which a stranger reaches a secret or the token.
It asks nothing on the network, so no foreign program gets a token of GitHub.
A repository without a workflow passes.

[.github/zizmor.yml](../../.github/zizmor.yml) holds the settings for the step and for a run by hand, and it switches these audits off:

| Audit | Why it is off |
|---|---|
| `artipacked`, `unpinned-uses`, `secrets-inherit`, `self-repository` | The rules `credentials`, `pin`, `secrets` and `own` of [the step](#the-form-of-a-workflow) refuse the same, and one place needs only one waiver |
| `dependabot-cooldown` | Dependabot waits by itself before it proposes a new release |

A comment on the line of a finding or the line above waives it there, with its reason behind the brackets:

```yaml
on:
  # zizmor: ignore[dangerous-triggers] the job checks who wrote the comment and runs no code of the pull request
  issue_comment:
```

zizmor reads no comment inside the script of a step, so a waiver for a script stands on the line of its `run`, behind the `|`:

```yaml
- run: | # zizmor: ignore[github-env] the version comes from a file of this repository
    printf 'VERSION=%s\n' "$(cat version.txt)" >> "${GITHUB_ENV}"
```

Above the `run` it has no effect on some audits, such as `github-env` (tried on 2026-12-26).
