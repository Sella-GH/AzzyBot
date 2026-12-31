---
title: Community files
type: rules
summary: Which community files a public repository keeps, who reads each, what each holds, and the rules of the readme, the issue forms, the security policy and the credits.
audience: [agent, human]
last_reviewed: 2026-12-24
status: current
---

# Community files

These rules apply to the files that GitHub shows to everyone who finds the repository.
They are the first thing that a user, a reporter or a new contributor reads, so each one answers the first question of its reader and leads to the page that owns the detail.

## The files

| File | Reader | Holds |
|---|---|---|
| [README.md](../../README.md) | A user first, then a contributor | What the project is and offers, its state, where a user starts, where a contributor starts, where to get help, the licence |
| `CONTRIBUTING.md` | A new contributor | The way from an idea to a merged pull request, step by step, with a link to the rule behind each step |
| `CONTRIBUTORS.md` | Everyone | The people credited for the project, where it keeps such a list |
| `CODE_OF_CONDUCT.md` | Everyone | A standard text, and where to report a breach |
| `SECURITY.md` | A reporter of a vulnerability | What the policy covers, which versions get a fix, how to report in private and what happens next |
| `.github/ISSUE_TEMPLATE/` | A reporter | One form for each kind of issue, and in `config.yml` the contact links |
| [.github/PULL_REQUEST_TEMPLATE.md](../../.github/PULL_REQUEST_TEMPLATE.md) | The author of a pull request | The sections of a description |
| `CHANGELOG.md` | A user who updates | What changed for a user in each version |

## Rules for every file

1. **A community file leads to the page that owns a rule and does not restate it,** because a second copy drifts from the first ([one fact, one home](030-documentation.md#principles)).
2. **The first lines say who the file is for and what it gives,** so a reader decides from them whether to read on.
3. **The [writing rules](030-documentation.md#writing-rules) and the rule on [front matter](030-documentation.md#front-matter) apply,** also to the forms.
   A standard text that is adopted word for word, such as the code of conduct, is the exception from the writing rules.
4. **A link to a form, the issues, the discussions or the security tab is an absolute address,** because those pages are not files.
   A link to a file stays [relative](030-documentation.md#writing-rules).
   An issue form and the readme of a package use only absolute addresses, because they are shown on a page where a relative link leads nowhere.
5. **A public file names no private repository, no private address and no internal tool,** because its reader cannot open them and learns something that was not meant for them.

## The readme

1. **It keeps this order:** the name and one sentence, *About* with the features and the state, *Get started*, *Contribute*, *Get help*, *Built with*, *Licence* and *Credits*.
   A user finds what the project does before anything that a contributor needs.
2. **A feature line names what a user gains and links the page that proves it.**
   A number that changes by itself stays on that page.
3. **The state says whether something is published and how to get it,** because a user otherwise searches for a package that does not exist.
4. **A code sample has one home.**
   The readme links a longer one instead of repeating it.

## The contributor guide

1. **It walks through one contribution in the order in which it happens,** so a new contributor can follow it from top to bottom: find or open an issue, set up, change, check, push, open the pull request, the review, the merge.
2. **Every command in it works in a fork,** because a new contributor has no rights in the repository.
3. **It says under which licence a contribution is released,** so nobody has to ask afterwards.

## The issue forms

1. **Each form sets exactly one issue type and no prefix in the title,** because the type already says what the issue is.
2. **A number of two digits at the start of the file name orders the forms,** since GitHub sorts them by name.
3. **Each form opens with a text** that says what it is for, links the other forms, and asks for no secret, host name or personal data.
4. **A field is required only when nobody can work without it,** because every required field costs reports.
   Each form ends with a required box that the reporter removed every secret and personal detail, since an issue is public.
5. **An `id` is lower case with hyphens, a label is in sentence case, and a field for a version shows an example,** so the forms look alike.
6. **Blank issues are off,** and `config.yml` links the place for questions, the documents and the security policy, so that each request reaches the right place.
7. **A link to a form carries only the `template` parameter,** because the form sets the rest, and a link that repeats it goes stale.

## The security policy and the code of conduct

1. **The security policy owns how a vulnerability is reported,** and the [security rules](080-security.md#reporting-a-vulnerability) lead to it.
2. **It promises no response time that nobody has agreed to,** because a broken promise is worse than none.
3. **It says that only the newest version gets fixes, unless the project supports more,** and does not list every old version, because such a list is out of date after each release.
4. **The code of conduct is adopted whole with the contact filled in,** so that a reader knows it as the standard text.
   In a public repository the contact is the private report form of the *Security* tab, because a report there reaches the maintainers without being public and names nobody's e-mail address.
   A new version of it is taken over in a pull request of its own, so that its changes are read by themselves.

## The changelog

1. **Only what a user notices gets an entry,** in the words of a user and under `## [Unreleased]` until the release, because a user reads it before an update.
2. **A fix for something that was never released gets no entry,** because no user had the problem.
3. **A security fix says what to do and not how to attack** ([reporting a vulnerability](080-security.md#reporting-a-vulnerability)).
4. **Published entries stay as they were written,** as every [history record](030-documentation.md#writing-rules) does.

## The credits

1. **People are listed by their GitHub login with a link to their profile,** because that is the name they chose to work under.
2. **The first merged pull request of a person adds them,** in the same pull request or right after the merge.
3. **Bots and coding assistants are not listed** ([attribution](040-commits-and-prs.md#attribution)).
