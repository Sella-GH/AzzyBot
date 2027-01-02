---
title: Code review
type: rules
summary: The baseline that every pull request is checked against, the five review guidelines that always apply, the automatic review loop, how to wait for a person, and how a finding is reported.
audience: [agent, human]
covers: [scripts/Test-PullRequestReady.ps1, scripts/PullRequestReady.psm1, scripts/PullRequestRead.psm1, scripts/PullRequestWorkflow.psm1]
last_reviewed: 2026-12-30
status: current
---

# Code review

Every pull request is checked against its diff before it merges: by the owner, or by the coding agent that wrote it before it hands the change over.
A green build proves nothing for the rules that no analyser enforces.

## Baseline

1. **The request, no more.**
   The change does what the issue or task asked and keeps to its [scope](010-working-rules.md#scope-and-decisions).
2. **Evidence, not claims.**
   The *Validation* section lists the commands that ran and says what was not verified.
   Run a check again when the diff gives a reason to doubt a summary.
3. **Tests that can fail, and no more than needed.**
   New behaviour comes with a test that fails without the change.
   The review compares the new tests with those that were there, and one that finds no mistake of its own is merged into another or goes ([only the tests that are needed](070-code-layout.md#only-the-tests-that-are-needed)).
   Where a part has no tests, the pull request says how the change was tried.
   A test that was weakened, skipped or deleted to get green is a defect.
4. **A changed screen that somebody has looked at.**
   A build does not show a layout that clips, a text that is missing or a control that does nothing.
   The author runs the program and uses what changed, and the pull request shows [screenshots](040-commits-and-prs.md#reports) of what users see and says what was tried and what was not ([the running program](010-working-rules.md#the-running-program)).
5. **Framework first.**
   New code does not rebuild what the platform, a package in use or this repository already offers.
   A check can see only the form of the [line](010-working-rules.md#framework-first), so the review judges whether the search was real and whether the reason holds.
6. **Conventions that the build does not enforce.**
   Check every changed line against the pages of the handbook for its language, above all the rules that no analyser reports.
7. **Suppressions and warnings.**
   A finding is fixed, or [suppressed](050-writing-style.md#comments) as narrowly as possible.
   A suppression of something that the code could fix is a finding of the review.
8. **Secrets, identifiers and outside input.**
   Nothing that the [security rules](080-security.md) keep out of files appears in the diff, the commit messages or the text of the pull request, and a value from outside is checked before it is used.
9. **Shared state.**
   A change of a workflow, a release step, a tag, a secret or a permission follows the rules for [releases](010-working-rules.md#releases) and those of the page *Workflows*, in a repository on GitHub, because its mistake reaches everyone at once.
10. **Documentation.**
    The [documentation pass](030-documentation.md#after-every-change) was done, and documents that the change makes stale are corrected in the same pull request.
11. **Attribution.**
    Commits and the pull request name only human authors ([attribution](040-commits-and-prs.md#attribution)).
    The review reads for a wording that the check does not know.

## Review guidelines

The section `## Review guidelines` of [AGENTS.md](../../AGENTS.md#review-guidelines) lists the rules that no analyser or check enforces, each in one line with a link to the page that owns it.
An automatic reviewer reads that section and reports a breach as a finding, and every other reviewer checks the same lines.

1. **These five guidelines come first:**

   - A file does one job ([one job per file](070-code-layout.md#one-job-per-file)).
   - A comment says only what the code cannot ([comments](050-writing-style.md#comments)).
   - A resource that must be released before the code after it gets a block of its own ([resources](070-code-layout.md#resources)).
   - No code rebuilds what the framework, a package in use or this repository already offers ([framework first](010-working-rules.md#framework-first)).
   - A test finds a mistake that no other test finds ([only the tests that are needed](070-code-layout.md#only-the-tests-that-are-needed)).

2. **The guidelines of the project follow them,** each for a rule of its own pages.
3. **A rule moves out of the section when a check starts to enforce it, and into it when a check is removed,** so the section stays a list of what only a reader can see.

## The automatic review loop

These rules apply where Codex reviews the pull requests of the repository.

1. **A pull request merges only after the review of its head commit.**
   Either the review has no findings, or every remaining one has been answered as something that a page of the handbook already settles.
2. **Check each finding against the code.**
   Fix the real ones, and answer the false ones with the reason, because an unanswered finding comes back in the next round.
   Then mark the finding as resolved on GitHub, because a pull request with an open one does not merge, whichever commit the finding is for.
3. **After every push, comment `@codex review` once,** because a push alone starts no new review.
   Do the same once for a new pull request that Codex does not review by itself, such as one of a contributor.
4. **A pull request that a workflow or a dependency bot opened needs no such review,** since nobody wrote its code here.
   The other gates still apply to it.
5. **In a stack, every layer has its own review,** and the stack merges when every layer is done.
6. **Stop when the rounds go in circles:** when each fix brings a new finding of the same kind in the same code, when a settled finding comes back, or when the fixes grow the change beyond its task.
   After the third such round, push no further fix and ask the owner.
   Name the rounds, what each found and fixed, and the ways out: merge with the remaining findings answered, cut the change back to what is settled, or move the open cases into an issue.
7. **While Codex is at its usage limit, a reviewer of our own takes its place,** because nobody then waits for the limit.
   It is a coding agent that did not write the change, and it only reads.
   - It gets the pull request, its head commit and the [review guidelines](#review-guidelines), and not what the author thinks of the change, because it would otherwise look only there.
   - The other rules of this loop hold for it too, but after a push it reads the new head and nobody comments `@codex review`.
   - The pull request names the head that it read, its findings and what became of each, because no state in a comment shows them.

### Knowing when the review is done

The sign is the state in the summary comment, not the arrival of a comment, because the comment is posted when the review starts.
It carries a hidden line `<!-- codex-review-state:v1 {...} -->` that changes as the review goes on.

| What the pull request shows | Meaning |
|---|---|
| No summary comment, or `commit_sha` is not the head commit | The review of the head commit has not started: comment `@codex review` after a push |
| `status` `running` | Keep waiting, usually 5 to 10 minutes |
| `status` `failed` | The review ended without a result, for example at a usage limit, so its other fields say nothing: comment `@codex review` again, or at the limit use [a reviewer of our own](#the-automatic-review-loop). The state stays `failed` until the new review starts |
| `status` `completed`, `has_any_findings` `false` | Done without findings |
| `status` `completed`, `has_any_findings` `true` | Done with findings as comments on the diff, and `has_unresolved_findings` says whether one is still open |

[Test-PullRequestReady.ps1](../../scripts/Test-PullRequestReady.ps1) reads this state with everything else that a merge waits for: an open pull request without a conflict, no open finding of any review, the checks and the commit statuses of its head, and the status `local-check`.
It only reads, and prints each reason against the merge and the head commit.
Run it in the background, where `-Wait` reads every 30 seconds until waiting cannot change the answer, for about 15 minutes at most:

```bash
pwsh scripts/Test-PullRequestReady.ps1 -PullRequest <number> -Wait
```

It ends with 0 when the pull request is ready, 1 when it is not and 2 when the check itself failed, because an answer that nobody could read is no pass.
Give the head that it prints to `gh pr merge --match-head-commit`, so that a later push is not merged unseen.
It asks for no check run where no workflow file starts for a pull request, because the run would never come.
`-WithoutCheckRuns` is for a pull request that every workflow leaves out, for example by its paths, `-WithoutCodex` for a project where Codex does not review and for a review of our own, and `-WithoutLocalCheck` for one where no status is posted.
[The rules for merges](010-working-rules.md#reviews-and-merges) say what else has to hold before a ready pull request merges.

## Waiting for a person

A person can take hours to merge or to review, so a session waits for the event and does not ask again and again.
[`gh event listen`](https://cli.github.com/manual/gh_event_listen) ends with the first event of the pull request.
It is a [preview](https://docs.github.com/en/integrations/how-tos/using-github-event-streams) for accounts that GitHub has switched on (2026-12-30).

1. **Start the listener in the background first, and read the pull request once it prints `Listening for events`,** because an event from before that moment is never delivered:

   ```bash
   gh event listen --resource https://github.com/<owner>/<repository>/pull/<number> --event com.github.pull_request.state.changed.v1,com.github.pull_request.review.submitted.v1 --timeout 2h
   ```

2. **Read the pull request again after every end of the listener, also after exit code 8, which says that the time is over.**
   An event is lost while the connection is broken, one can come twice, and a reply to a comment on the diff counts as a review, so only the pull request itself says what happened.
   Start the listener again while the answer is still open.
3. **Never wait with it for the checks of a merge.**
   It reports no commit status, such as `local-check`, and no edited comment, such as the state of the [automatic review](#knowing-when-the-review-is-done).
   `Test-PullRequestReady.ps1 -Wait` reads both.
4. **Where the account has no access to the preview, read the pull request every few minutes instead,** because the listener then ends at once with an error.

## Reporting a finding

1. **Name the file and line, what goes wrong, the state or input that triggers it, and a fix,** so the author can check the finding without guessing.
2. **Say whether it blocks the merge.**
   A preference that no page backs is a suggestion and never a blocker.
3. **A trade-off that a page records as settled changes only with new evidence,** or every review opens it again.
