---
title: Workflows
type: rules
summary: Rules for GitHub Actions - what starts a workflow, names, limits and waiting, the pins, permissions and secrets, values and scripts, caches, the runner and the choice of an action.
audience: [agent, human]
last_reviewed: 2026-12-26
status: current
---

# Workflows

These rules apply to every workflow and every action of this repository.
The pitfalls of GitHub Actions and of `gh` are on [the page of their own](230-github-actions.md).
The local check refuses what breaks the [form](../500-operations/110-form-of-a-workflow.md) behind these rules, and the review looks at the rest.

## What starts a workflow

1. **A workflow starts on its own only on an event that the repository gave it.**
   Each automatic trigger is listed in one place that a check compares, so a new automatic run is a decision and no accident.
   A start by hand needs no entry.
2. **A workflow that other repositories call has only `on: workflow_call`** and no start by hand, with typed inputs, the secrets passed by name and never `secrets: inherit`.
   Its caller then sees everything that it gives away.
3. **No workflow starts on `pull_request_target` or `workflow_run`.**
   Both give a run that the code of a fork can influence a write permission and the secrets.
   A workflow that needs another one calls it with `workflow_call`, and one that starts on `pull_request` reads the repository only and gets no secret.

## Names, limits and waiting

1. **Every workflow, every action and every job has a `name`,** also a job that only calls a workflow, because the page of a run and the list of the checks show it.
   A check that a merge requires is known by the name of its job.
   A new name therefore goes into the settings of the repository at the same moment, because the merge otherwise waits for a check that never comes.
2. **Give each job a time limit and each workflow a concurrency group,** because a stuck job runs for hours and an outdated run goes on beside the new one.
   A called workflow has no group of its own, because that of its caller holds.
   One that also starts by hand or has several callers keeps its own, under another name than theirs, because two of its runs could otherwise overlap.
3. **A run that publishes or deploys is never cancelled while it runs,** because it would leave half of its work behind, and it says what happens to the runs that wait:

   | The run | Key | Reason |
   |---|---|---|
   | Publishes a version | `queue: max` | Every version has its turn. Without the key a third run cancels the second one while it waits |
   | Puts the newest state online, such as a site | `queue: single` | The newer run holds everything of the older one, so it may replace it while it waits |

4. **No two workflows share the name of a group,** because a group holds for the whole repository, and one workflow would cancel the other.
   Capital letters make no difference.
   Two workflows that must wait for each other share one on purpose and say so in the waiver.
5. **A step or a job that runs after a failure has `if: ${{ !cancelled() }}`,** because `always()` also goes on after somebody stopped the run.
   `always()` is only for a job that sums up the results of others: it would otherwise be skipped in a cancelled run, and [a skipped job counts as passed](230-github-actions.md#what-starts-a-run).

## Pins

1. **Pin every action to a full commit SHA** with the version in a comment, because a tag can be moved to other code.
2. **The version is a tag that points to the pinned commit,** because nobody can see from a SHA which release it is, and a wrong version hides a known vulnerability.
3. **The commit comes from the repository of the action itself:** from a tag, or from the default branch when the action has no releases.
   GitHub also shows the commit of a fork under the name of the original, and no reader can see the difference.
4. **No action has a known vulnerability.**
   An advisory without a fix gets an exception for its address, with the reason and the date.
   The [comparison of the pins](../500-operations/120-pins-of-the-actions.md) checks these three rules.
5. **An action or a workflow of this repository is named with `$/`,** as in `uses: $/.github/actions/<name>`.
   That is the commit that runs, without a checkout, and `./` is whatever lies in the folder of the runner, also what an earlier step put there.

## Permissions and secrets

1. **Give each job only the permissions that it needs,** so a compromised step can do little.
   The top of a workflow gives only read permissions, and a write permission stands at the job that uses it, because one at the top reaches every job.
   Each write permission has a comment that says what the job does with it, so a reader sees which one is no longer needed.
   A job that calls a workflow passes every permission that the called one asks for, also the read ones at its top, because GitHub otherwise does not start the run.
2. **A checkout stores no credentials** (`persist-credentials: false`), because every later step could read the token.
3. **A job that reads a stored secret names an `environment`, and the secret is stored in that environment,** also when the job only scans, and also when the value is an address and no key, because a secret of the repository is open to every job of every workflow.
   A job that is no deployment sets `deployment: false` there, so that the page of the repository shows none.
   A job that calls a workflow cannot name an environment, so the called job does, and the caller passes the secret by its name.
4. **A job signs in with OpenID Connect where the other side offers it,** because that token holds for one run, and nobody can steal or has to renew it.
   A stored key is for a service without it, and the page on CI names the key and the reason.
5. **A job uses the token of the run, and for another repository a deploy key or the token of a GitHub App.**
   A personal token stands only where none of them is accepted.
   It is then a fine-grained one that reads one repository and has an end date, and the page on CI names the reason, because one of the old kind reaches all that its owner can reach.

## Values and scripts

1. **Pass inputs to a script through environment variables,** never by writing an expression into the script, because the text of an expression becomes code.
2. **A step passes a value on as an output.**
   `GITHUB_ENV` and `GITHUB_PATH` take only a fixed text and a folder that the step made itself, because they change what every later step runs, and an output reaches only the step that names it.
3. **A value of several lines goes to the next step as a file,** because the text behind the delimiter of such an output is read as further outputs, and a file has no delimiter.
4. **A choice between two values is `case(<condition>, <value>, <fallback>)`,** because `<condition> && <value> || <fallback>` gives the fallback when the value is empty, `0` or `false`.
   A default without a condition stays `<value> || <fallback>`.

5. **A script for Bash in a step passes ShellCheck with all its optional checks and writes with `printf` and not with `echo`,** as a [shell script](330-shell.md) does, because it can fail in the same ways.

## Caches

1. **A job that uses a cache says which access it has, with `cache-mode`,** because nobody signs or checks a cache, and a later run executes what a foreign one wrote into it.
   A mode that writes stands only in a workflow that no stranger can start.
2. **A workflow that publishes or deploys has `cache-mode: none` at its top,** because a changed cache would otherwise end in the published files.
   `Publish` in [the project module](../500-operations/030-local-check.md#the-project-module) lists these workflows.
3. **A called workflow has no `cache-mode`, unless it is `none`,** because the whole run stops when a called job asks for more than its caller allows.
4. **A cache never holds a secret,** because everybody who can start a run can read it.

## Runners and actions

1. **A job runs on `ubuntu-slim`** unless it needs Docker, Windows, more speed or more than its limit of 15 minutes, because the small runner costs least.
2. **Look for an existing action before writing one,** in this order: the `gh` command line and the official actions, the actions of the vendor of the tool, other widely used and maintained actions.
   For an action of a third party, the pull request names who maintains it and which token it receives, because its code runs with that token.
   What was compared with a new action is a [call-out](010-working-rules.md#framework-first) too.
3. **Delete the runs of a workflow whose file was deleted,** so the list of the *Actions* tab shows only what exists.
   The first command lists their numbers, and the second one deletes one run:

   ```bash
   gh api --paginate repos/<owner>/<repository>/actions/runs --jq '.workflow_runs[] | select(.path == ".github/workflows/<file>") | .id'
   gh api -X DELETE repos/<owner>/<repository>/actions/runs/<run id>
   ```

   The runs of GitHub's own workflows, such as those of Dependabot and Copilot, stay, although they have no file either: their `path` starts with `dynamic/`.
   A workflow that was changed or switched off keeps its runs, because they record what ran.
