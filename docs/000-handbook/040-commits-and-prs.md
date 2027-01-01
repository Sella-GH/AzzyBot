---
title: Commits and pull requests
type: rules
summary: How commit subjects and pull requests are written, which changes get a report with screenshots or numbers, how pull requests merge, and why no text names a coding assistant.
audience: [agent, human]
covers: [.github/PULL_REQUEST_TEMPLATE.md, scripts/AttributionCheck.psm1, scripts/TitleLengthCheck.psm1]
last_reviewed: 2027-01-01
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
5. **A visible change comes with screenshots and a change about numbers with the numbers,** in [a report](#reports), because a diff shows neither.
6. **The text of a pull request follows the same [security rules](080-security.md#secrets-and-identifiers) as a file,** because GitHub keeps every edit of it.

## Reports

A report is a Markdown document in the *Artifacts* tab of a pull request, where pictures and tables have room and a new version replaces the old one.
The tab is [a preview of GitHub](https://docs.github.com/en/pull-requests/reference/pull-request-artifacts) (2026-12-30), and that page says how a reader switches it on and what has changed when a command here fails.

1. **Two kinds of change get a report, and no others,** because a tab full of reports is not read:

   | Change | Name of the report | Holds |
   |---|---|---|
   | What a user sees | `screenshots` | The same view before and after, side by side in a table, in the light and the dark theme where the program has both |
   | What is about numbers, such as speed, coverage, size or the number of tests | `numbers` | The numbers before and after in a table, how they were measured, and a `mermaid` chart where it helps |

2. **The text of the pull request keeps the result in one sentence and says that the report exists,** because the tab is easy to miss and not everybody has switched it on.
3. **The report keeps its name and belongs to no commit from its first version on** (`--commit ""`), so a later version replaces it and it stays in the tab.
   A report that belongs to a commit disappears from the tab with the next push, and no later version can take the commit away: delete it and publish it again.
   Its first line names the commit that it shows, and a push that changes the view or the numbers brings a new version.
4. **A report follows the [security rules](080-security.md#secrets-and-identifiers) like a file:** no name, personal path, address or secret and no real data of a person, also not inside a picture.
   In a public repository everybody can read it, and an uploaded picture cannot be taken back.
5. **Without the tab, the screenshots and the numbers go into the text of the pull request,** with `--attach` of `gh pr create` or `gh pr edit` for the pictures, because no pull request waits for a preview.
   A contributor without write access can neither publish a report nor use `--attach`, and drags the pictures into the text on the website instead.

The pictures need an [extension of the GitHub CLI](https://github.com/github/gh-pr-artifact), installed once on each computer with a fixed version:

```bash
gh extension install github/gh-pr-artifact --pin v0.5.1
```

The report names each picture by its path, such as `![The settings before, light](before-light.png)`, and `--attach` stands once for each of them:

```bash
gh pr-artifact publish <number> --name screenshots --body-file <report>.md --commit "" --attach <before>.png --attach <after>.png
```

## Attribution

1. **Commits and pull requests name only human authors.**
   No AI tool is the author or the committer of a commit.
   The texts carry no `Co-Authored-By` trailer for an AI model, no "Generated with" line and no other note that a coding assistant wrote them.
   There is no exception, also not for a footer that a tool adds by itself: remove it.
   The history then shows who is responsible for a change, and a footer of a tool adds nothing to that.
2. **Read the message of a squash merge before you confirm it.**
   GitHub adds a `Co-authored-by` trailer for every author of the branch other than the one who merges.
   A stack merges without showing the message, so look at the authors and messages of its commits before.
3. **The review looks for every form,** because a check cannot read intent.
   A sentence that only talks about attribution is no finding, because the check reads the author and the committer of each commit, and in a text only a trailer or a line of its own.
   Where the check of the pull request text runs, it refuses the known forms, except in a pull request of Dependabot and of a bot that the [configuration](../500-operations/010-text-checks.md#the-configuration) exempts.
