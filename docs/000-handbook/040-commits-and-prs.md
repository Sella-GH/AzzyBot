---
title: Commits and pull requests
type: rules
summary: How commit subjects and pull request descriptions are written, which prefixes are left to bots, how pull requests merge, and why no text names a coding assistant.
audience: [agent, human]
covers: [.github/PULL_REQUEST_TEMPLATE.md, scripts/AttributionCheck.psm1, scripts/TitleLengthCheck.psm1]
last_reviewed: 2026-12-26
status: current
---

# Commits and pull requests

These rules apply to every commit and pull request of the repository.

## Commits

1. **Write a short imperative subject of at most 72 characters in British English,** for example `Add the export of a playlist`.
   A list of commits cuts off a longer one.
2. **Keep each commit to one change.**
   A focused commit can be reviewed and reverted on its own.
3. **Leave bracketed prefixes to bots.**
   A bot sets one for each ecosystem, such as `[Actions]`, so a prefix shows at a glance that no person wrote the commit.
   A person writes none and does not rename the commits of a bot.
4. **Stage by path, never everything at once,** because the working folder may hold files of another task or another session.
5. **Commit with the identity of the person who is responsible,** never with one of an assistant.

## Pull requests

1. **One pull request, one task, one subject.**
   Write its title like a commit subject, because a squash merge makes it the subject of the one commit on `main`.
   GitHub appends ` (#<number>)` to it, so the title has at most 72 characters minus the length of that suffix.
2. **Name the branch after the task,** `<area>/<issue>-<short name>`, so a list of branches says what each is for.
3. **Merge by squash only.**
   The history of `main` is then one commit for each pull request, and a revert takes one commit.
4. **Fill the sections of the pull request template,** so a reviewer can decide without reading every line of the diff first:

   | Section | Holds |
   |---|---|
   | *What and why* | The change of behaviour, and the issue that it closes (`Closes #<number>`) |
   | *Validation* | The commands that ran with their results, what was not verified, and the [`Framework first:` line](010-working-rules.md#framework-first) for a change of code |
   | *Documentation* | The documents added, updated or removed, or the [line that says why none was](030-documentation.md#after-every-change) |
   | *Call-outs* | What a reviewer must not miss: a change of a public API, a contract or a database, a new dependency or setting, generated files, a security effect, a limit of a platform |

   Generated files are named so that nobody reads them line by line.
   A page of the project can name further call-outs, for what a reviewer easily misses only there.
   Delete *Call-outs* when nothing applies.
5. **A visible change comes with a screenshot,** because a diff does not show how it looks.
6. **The text of a pull request follows the same [security rules](080-security.md#secrets-and-identifiers) as a file,** because GitHub keeps every edit of it.

## Attribution

1. **Commits and pull requests name only human authors.**
   They carry no `Co-Authored-By` trailer for an AI model, no "Generated with" line and no other note that a coding assistant wrote them.
   There is no exception, also not for a footer that a tool adds by itself: remove it.
   The history then shows who is responsible for a change, and a footer of a tool adds nothing to that.
2. **Read the message of a squash merge before you confirm it.**
   GitHub adds a `Co-authored-by` trailer for every author of the branch other than the one who merges.
   A stack merges without showing the message, so look at the authors and messages of its commits before.
3. **The review looks for every form,** because a check cannot read intent.
   A sentence that only talks about attribution is no finding, because the check looks for a trailer or for a line of its own.
   Where the check of the pull request text runs, it refuses the known forms, except in a pull request of Dependabot and of a bot that the [configuration](../500-operations/010-text-checks.md#the-configuration) exempts.
