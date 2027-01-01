---
title: Documentation standard
type: rules
summary: Where each kind of document lives, the document types, the front matter and writing rules, the size limits, the entry points and the documentation pass after every change.
audience: [agent, human]
covers: [scripts/Test-Documentation.ps1, scripts/DocsCheck*.psm1, scripts/DocsCoverageCheck.psm1, docs/900-templates/**]
last_reviewed: 2027-01-01
status: current
---

# Documentation standard

These rules apply to every document of the repository, whoever writes it.
They exist so that a fact has one obvious home, a reader can decide from a few lines whether a document is relevant, and no document silently goes out of date.

## Principles

1. **One fact, one home.**
   Every fact has one document that owns it, and every other document links to it, because two copies drift apart.
   Search before you write (`git grep -n -i "<term>" -- "*.md"` and the [documentation index](../README.md)).
2. **A found inconsistency is fixed, not only reported.**
   When a document, a reference file or a copy of data disagrees with its source, correct it from the source: the code wins over a document, and a product's own files win over a copy of them.
   A small correction goes into the current pull request.
   A larger one gets a pull request right after, or an issue when the information is not at hand.
3. **One type per document.**
   A document that starts to need a second type is split and the parts are linked ([document types](#document-types)), because a reader who looks something up does not want to read a story.
4. **Entry points are routers.**
   [AGENTS.md](../../AGENTS.md) and [README.md](../../README.md) are short and point into [docs/](../), and they repeat no detail kept elsewhere.
5. **Mark what is not true yet.**
   A plan or a feature in progress is a document with `status: draft`, or a section that opens with `Not in force yet (<what makes it true>)`.
   A reader otherwise takes it for current behaviour.
6. **No decision records.**
   A rule and its reason go into the document that owns the fact, and history lives in Git and the changelog, because a reader needs the rule that holds now and not the path to it.
   Decision records from before this rule stay as history with the type `history`.
7. **The repository is complete on its own.**
   Every rule stands here with its reason, because a reader may have nothing else at hand.
8. **State what the repository cannot show, and link the configuration instead of copying it.**
   A copied value is wrong after the next change of the original.

## Where documents live

The folders under `docs/` are numbered in reading order with three digits, so a folder or page can be added without renumbering the others.
A folder is created by the task that fills it, and an empty folder is never created.
Only `docs/site/`, the pages and settings of a published site, has no number, and neither have its pages.

| Folder | Types | Answers | Needed |
|---|---|---|---|
| `000-handbook/` | `rules`, `reference`, `guide` | Which rules apply to every change | yes |
| `100-architecture/` | `architecture` | How it works and why it is built that way | when there is something to say |
| `200-development/` | `guide`, `reference` | How to set up, build and test | yes |
| `300-guides/` | `guide` | How to do one task, one task for each page | optional |
| `400-reference/` | `reference` | What exactly something is: tables to look things up | optional |
| `500-operations/` | `runbook`, `reference` | How the checks, the releases and the servers are run | optional |
| `600-knowledge/` | `knowledge` | Which pitfalls are known and how to avoid them | optional |
| `800-plans/` | any, with `status: draft` | Which planned work is still open | optional |
| `900-templates/` | the templates | What a new document starts from | yes |

1. **A page carries a three-digit number in steps of ten,** `000-`, `010-`, `020-`, so a later page finds a free number in the right place.
   In the handbook a number that ends in 0 belongs to a general page and one that ends in 5 to a page of the project ([how the pages are numbered](000-overview.md#how-the-pages-are-numbered)).
2. **A general page is never changed for the project.**
   A rule or an exception of the project goes into a page of its own, so a reader sees at once what is particular here.
3. **A page in `300-guides/`, `800-plans/` or `900-templates/` needs no number,** because nobody reads these pages in order.
   A guide that is published on a site has none: it is `300-guides/<name>.md`, and the menu of the site sets the order, because a released package links its address and cannot be edited afterwards.
4. **File names are lower case with hyphens,** except the fixed names that tools expect: `README.md`, `AGENTS.md`, [CLAUDE.md](../../CLAUDE.md), `CHANGELOG.md`, `CONTRIBUTING.md`, `CONTRIBUTORS.md`, `CODE_OF_CONDUCT.md`, `SECURITY.md`, `PULL_REQUEST_TEMPLATE.md` and `SKILL.md`.
5. **`100-architecture/` begins with an overview, `005-overview.md`, and then has one page for each subsystem,** so a new reader finds the start at once.
   The subject of the first page counts, so one that gives the overview under another name keeps it.
6. **A plan is deleted when it is done.**
   What still guides future work moves into the document that owns the fact, and Git keeps the rest.

### Files outside docs

| File | Public repository | Private repository |
|---|---|---|
| `README.md`, `AGENTS.md` and `CLAUDE.md` | yes | yes |
| On GitHub, `.github/copilot-instructions.md` and the pull request template | yes | yes <!-- conventions-check: allow link-first-mention - The file can be missing --> |
| `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`, `CONTRIBUTORS.md` where people are credited and, on GitHub, the issue forms | yes | no, because nobody outside can use them |
| `CHANGELOG.md` | with the first release | with the first release |
| `LICENSE` | the owner chooses | the owner chooses |

## Document types

Start a new document from the template of its type in [docs/900-templates/](../900-templates/).

| Type | Answers | Shape |
|---|---|---|
| `index` | Which documents exist? | The generated [documentation index](../README.md) |
| `guide` | How do I do one task? | Goal, prerequisites, a `###` heading for each step under `## Steps`, how to check the result |
| `runbook` | How do I operate something by hand? | Numbered steps, each with what you should see and what to do otherwise |
| `reference` | What exactly is X? | Tables and lists to look things up, no narrative and no procedure |
| `architecture` | How does it work and why? | The parts, how they work together, the constraints, links to the code |
| `rules` | What must I always or never do? | Numbered short rules, each with its reason |
| `knowledge` | What goes wrong here, and how do I avoid it? | One heading for each pitfall with symptom, cause, avoidance and date |
| `history` | What was decided or changed when? | Kept as it was written |

1. **The steps of a guide are headings, not a numbered list.**
   A reader can link to a step, the outline shows them all, and an anchor without a number stays when a step is inserted.
   A guide on a published site needs no fixed parts, and the page *Guides and the site* has the rules for its form.
2. **The steps of a runbook are numbered,** because its reader works through them in order and says which one failed.
3. **Rules are numbered, and a text refers to one by its bold title and a link to its page, never by its number,** because a new rule moves the numbers without anyone noticing.
4. **A rule without a reason is not finished.**
   Its reader cannot tell when it applies.
   A prohibition also names what to do instead.

## Front matter

Every Markdown file under `docs/` starts with YAML front matter, and so does one in a [further folder of documents](../500-operations/160-documentation-check.md#further-folders-of-documents).
The files in the root and under [.github/](../../.github/) carry none, because the tools that read them expect plain Markdown.

```yaml
---
title: Add a setting
type: guide
summary: The files to change, in order, when the application gets a new stored setting.
audience: [agent, human]
covers: [src/<Project>/Settings/**]
last_reviewed: 2026-12-23
status: current
---
```

| Key | Required | Value |
|---|---|---|
| `title` | yes | The name of the document, the same as its `#` heading |
| `type` | yes | One of the [document types](#document-types) |
| `summary` | yes | One sentence of at most 200 characters that lets a reader decide whether to open the file |
| `audience` | yes | `[agent]`, `[human]` or `[agent, human]` |
| `covers` | no | Paths or globs, relative to the root, of the files whose change makes the document stale |
| `last_reviewed` | yes | The date (`YYYY-MM-DD`) on which someone compared the document with the code |
| `status` | yes | `current`, `draft`, `deprecated` or `superseded` |
| `superseded_by` | with `superseded` | The path, relative to the root, of the document that replaces it |

1. **A value is a plain or a quoted YAML scalar.**
   A plain one holds no `: ` and no ` #` and starts with no YAML indicator such as `*`, so that every parser reads it.
   A `-` may start it when no space follows, as in `-Push`.
   Quote or rephrase a value that does.
2. **No other keys,** because no check reads them.
   The one exception is a page in `docs/site/`, which may also carry `uid` and keys that start with an underscore, because the site generator reads them.
3. **`last_reviewed` is a claim.**
   Set today's date only after comparing the document with the code.
   A document that was only moved, split or rewrapped keeps the date of its source, or the date on which the source last changed when it had none.
4. **`covers` names the files that a document states facts about,** not every file that it mentions and not a whole tree.
   A glob that matches almost every change makes people move the date without reading, so name exact paths before wide globs.
   In a glob `*` stands for any characters inside one folder, `?` for one character and `**` for any number of folders, and nothing excludes a file again.
   Every document that describes particular files has the key, and only one that describes none leaves it out.
   A moved, renamed or deleted file changes the entry in the same pull request, because an entry that matches no file asks for no review any more.
5. **A change of a covered file changes the document too.**
   Where the check of the pull request text runs, it fails when a pull request changes a file in `covers` and not the document, unless the document was reviewed today, the change only moves the pin of an action, or the pull request says why ([after every change](#after-every-change)).

## Writing rules

1. **One sentence per line.**
   A diff then shows which statement changed.
   A line has at most 400 characters, except table rows and code blocks, and a longer sentence is two sentences.
   The `covers` line of the front matter has no limit either, because it is a list of paths and no sentence.
2. **Start with the purpose.**
   The first line after the heading says in one sentence what the document is for.
3. **Stay inside the type.**
   A guide links to the architecture instead of explaining it.
   A reference may hold one sentence of advice where the reader would otherwise choose wrongly.
4. **Link at the first mention.**
   The first mention of a file or folder in a document is a relative link, because it works in a clone, on a branch and in a fork.
   A file of another repository is linked by its address.
   In a general page, a file that may be missing is named in code formatting without a link.
5. **Commands work when copied.**
   A command that the reader runs stands in a fenced block with its language, one command per line, with placeholders in angle brackets (`<version>`), and runs from the root of the repository.
   A command that a sentence only names may stay inline.
6. **A measurement, a test result or a "not tried yet" carries its date,** because it ages.
7. **No numbers that change by themselves,** such as a count of files or tests, because nobody updates them.
8. **No secrets, host names or personal data** ([security](080-security.md#secrets-and-identifiers)).
   A placeholder is lower-case words in angle brackets, such as `<your host>`.
9. **British English, no em dash and no en dash** ([writing style](050-writing-style.md)).
10. **Delete what can never apply again.**
    A finished one-time step, a removed feature or a done migration misleads a reader who takes it for current, and Git keeps it.
11. **Never rewrite a history record.**
    Its value is that it says what was known then.
    The one exception is a link to a file that moved.
12. **Headings are stable.**
    A heading is a link anchor, so renaming one means correcting every link to it.
    A heading that another repository links to stays, with a pointer to the new place, until that link is corrected, because a pull request here cannot correct it.
    After the merge of a change that renames or renumbers pages, search the open issues, the drafts and the notes outside the repository for links to the old ones, because no check reads them.
13. **Mark a hazard with an alert, and nothing else.**
    A hazard is a step whose mistake leaks a secret or loses what cannot be got back.
    A guide marks it with `> [!WARNING]`, and the first sentence of the alert names the hazard.
    An alert that stands everywhere is read as nothing.
14. **Show alternatives as tabs only where the page is published on a site,** and only for the same thing in two forms, such as a command for two shells.
    GitHub shows the headings of the tabs as plain headings.

## Size limits

[AGENTS.md](../../AGENTS.md) has at most 8 KB (8192 bytes), and any other document at most 25 KB (25600 bytes).
All of `AGENTS.md` is loaded into every session, and a long page is not read to the end.
A page that reaches 90% of its limit is split by subject in the same pull request or the next, because the next change would otherwise be squeezed in: move a whole section to a page of its own and correct the links, and never compress the text to make it fit.
The documentation check gives [a notice](../500-operations/160-documentation-check.md#the-notice-for-a-long-page) for such a page, which fails nothing.
The generated part of the [index](#the-index) does not count, because nobody can shorten it.
A document of the type `history` has no size limit, because it stays as it was written.
`CHANGELOG.md` in the root has none either, because it grows with every release and its published entries stay as they were written.

## Entry points

1. **`AGENTS.md` holds, in this order:**

   1. one paragraph on what the repository is
   2. the source of truth in two lines
   3. the quick reference with the commands
   4. the hard rules
   5. the [review guidelines](060-code-review.md#review-guidelines)
   6. the documentation map
   7. the two sentences that say when to trust the guide and when to search further
   8. a link to the index of the skills

   Only what applies to every task belongs there, because everything in it is loaded into every session.
2. **A hard rule is one line with a link to the page that owns it.**
   The reason and the detail stay on the page, so the rule is never stated twice.
   Which rules qualify is a [working rule](010-working-rules.md#scope-and-decisions), and a thirteenth means that one of the twelve moves into its page or becomes a check.
3. **The skills are listed in [.agents/skills/README.md](../../.agents/skills/README.md), and `AGENTS.md` links only that index,** so a new skill does not make `AGENTS.md` longer.
4. **`README.md` is for people:** what the project is, how to start in a few commands, and links into `docs/`.
   In a project that makes releases, it also links the page that says how one is made, because that page is needed rarely and nobody remembers where it is.
5. **`CLAUDE.md` holds the line `@AGENTS.md` and no guidance of its own,** because that line loads the guide into the session and a link loads nothing.
   `.github/copilot-instructions.md` only points to `AGENTS.md`.
   Every assistant then reads the same text.

## Skills

1. **A skill has its home in `.agents/skills/<name>/SKILL.md`,** where most coding agents look.
   A file of the same name in `.claude/skills/<name>/` repeats its front matter and only points there, because that agent looks nowhere else.
   Edit only the first one.
2. **`SKILL.md` begins with a `name` and a `description`, and `agents/openai.yaml` beside it holds the name and the short text that Codex shows,** because an assistant decides from the description whether it needs the skill.
3. **A part of a skill that keeps growing goes into `notes/`,** one file for each subject, and `SKILL.md` says when to read which, so that a run loads only what it needs.
4. **A general skill holds nothing that is particular to the project.**
   That stands in a document that the skill reads.
   The skill can then be replaced as a whole.
5. **A new skill adds its line to the index of the skills,** because an agent that does not find it does the work without it.

## After every change

Every change ends with a documentation pass before it is committed, and it is not done before the pass is.

1. **Find the affected documents.**
   Take the documents whose `covers` match a changed file, search every `*.md` for the changed names, commands and settings, and look at the entry points.
2. **Add** what is new, in its home or in a new document from the template.
3. **Update** every affected document against the new code, and set `last_reviewed` to today on each one that you checked, also when nothing in it had to change.
4. **Remove** what the change made obsolete: done steps, gone features, links to removed files, a second copy of a fact.
5. **Generate the index again and run the check:**

   ```bash
   pwsh scripts/Test-Documentation.ps1 -WriteIndex
   pwsh scripts/Test-Documentation.ps1
   ```

6. **Record it in the pull request.**
   The *Documentation* section names what was added, updated and removed, or holds one of these lines:

   ```text
   Documentation: none needed - <reason>
   Documentation: not reviewed - <reason>
   ```

   The second is for documents that were moved or rewrapped without a comparison with the code.

## The index

The [documentation index](../README.md) is generated from the front matter of the documents, so it cannot disagree with them.
Never edit the generated part by hand: change the title or the summary in the document and generate the index again.
