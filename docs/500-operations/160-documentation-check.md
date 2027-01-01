---
title: The documentation check
type: reference
summary: The parameters, rules and notices of Test-Documentation.ps1, the links into neighbouring repositories, the files that it treats differently, the waiver for a line and the markers of the index.
audience: [agent, human]
covers: [scripts/Test-Documentation.ps1, scripts/DocsCheck*.psm1]
last_reviewed: 2027-01-01
status: current
---

# The documentation check

[scripts/Test-Documentation.ps1](../../scripts/Test-Documentation.ps1) enforces the [documentation standard](../000-handbook/030-documentation.md) on every tracked or untracked, not ignored Markdown file.
A finding is printed as `<path>:<line>: [<rule>] <message>`.
It reads the headings, the code, the tables and the raw HTML of a file with Markdig, the Markdown parser that PowerShell ships, also inside a quote and a list.
It exits with 0 when it is clean, with 1 when it has findings and with 2 when it was called wrongly or could not run.

## The parameters

| Parameter | Meaning |
|---|---|
| `-Root` | The root of a checkout, by default the current directory |
| `-WriteIndex` | Writes the generated part of the [index](../README.md) instead of checking |
| `-FixSentences` | Puts each sentence of a reported line on its own line instead of checking |
| `-Neighbours` | Also follows [the links into neighbouring repositories](#the-links-into-neighbouring-repositories) |
| `-NeighbourPath` | Reads a neighbour from another folder, as `<name>=<folder>`, and several as a list without spaces |

## The rules

| Rule | Finds |
|---|---|
| `links` | A relative link to a missing file or folder, a link in the wrong letter case, one that leaves the repository, or an anchor that no heading, no `id` of a tag and no `name` of an `<a>` gives. Links to the web are not opened, and links with another scheme (`mailto:`, `xref:`) and the tabs of DocFX (`#tab/<id>`) are skipped |
| `neighbours` | With `-Neighbours`, a link or a path in code into a neighbour whose file or folder is missing or in another letter case, or whose heading is gone |
| `front-matter` | A document under [docs/](../) or a [further folder](#further-folders-of-documents) without its front matter, with a missing, unknown or repeated key, with a value outside the standard, with a title unlike its heading, or with a review date in the future. Front matter in a file of the root |
| `covers` | An entry of the `covers` list that matches no file, with the letter case of the file. A page whose number ends in 0, a template and a record are left out, because a general page also names files that this project may not have |
| `numbering` | A folder of `docs/` that is not named `NNN-name` or has another name than its fixed number, a page of a numbered folder that is not named `NNN-name.md`, a number that two pages of a folder share, and a document that lies directly in `docs/` |
| `sentences` | A line of prose with more than one sentence, and a waiver without a reason or without a line that needs it |
| `line-length` | A line over 400 characters, except in tables, code and the `covers` line of the front matter |
| `size` | [AGENTS.md](../../AGENTS.md) over 8192 bytes or any other file over 25600 bytes. `CHANGELOG.md` in the root has no limit, and the generated part of the index does not count |
| `dash` | An em dash or an en dash |
| `hard-rules` | More than twelve hard rules in `AGENTS.md` |
| `index` | A generated part of `docs/README.md` that is missing or out of date |

## The notice for a long page

A page from 90 % of its size limit on gets a notice, because [it is split](../000-handbook/030-documentation.md#size-limits) before it reaches the limit, and nobody counts bytes by hand.
The notice stands before the last line and changes no exit code, and [the local check](030-local-check.md) shows it in its report too:

```text
docs/400-reference/010-settings.md:1: [size] notice: 23500 of 25600 bytes, so split the page by subject
```

## The links into neighbouring repositories

A page that moves in one repository breaks the links of the others, and no check of one repository alone sees it.
So with `-Neighbours` the check also reads the repositories that `documentation.neighbours` of the [configuration](010-text-checks.md#the-configuration) names:

```text
pwsh scripts/Test-Documentation.ps1 -Neighbours
```

The option is off by default, because the result depends on what lies beside the repository and not only on its own commit.
The local check does not run it either, so run it yourself before the merge of a change that moves, renames or removes a page or a heading.
Run it in every neighbour that links here and not in this repository, because only the links of a neighbour can break, and let `-NeighbourPath` name the folder with the change:

```text
pwsh scripts/Test-Documentation.ps1 -Neighbours -NeighbourPath shop-api=../worktrees/shop-api
```

| It follows | In the form |
|---|---|
| A link | `https://github.com/<owner>/<name>/blob/main/<path>` or `/tree/main/`, with its heading. A link to another branch or a commit is not followed, because it does not move with the page |
| A path in inline code or a code block | `../<name>/<path>`, `<owner>/<name>/<path>` with or without `@<commit>`, and `<name>/<path>` when the root of this repository has no entry of that name. The lines behind a path, such as `:12` or `:3-5`, and the text that a search prints there do not count. A path with a placeholder such as `<file>`, `*` or `$FILE` is skipped |

- **A neighbour is read from the folder beside this repository** that has its name, and from a linked worktree beside the clone that it belongs to.
  The files count as they lie there, so pull the neighbour first.
- **`-NeighbourPath` names another folder,** such as a worktree with a change that is not merged yet: `-NeighbourPath shop-api=../worktrees/shop-api`.
- **A link that names this repository itself** is checked in its own working tree, so it can lead to a page that the same change adds.
- **A relative link into a neighbour stays a finding of the rule `links`,** because GitHub cannot show its target.

A neighbour that is missing, as in a workflow on GitHub that checks out one repository, does not fail the run, but the run does not count as a pass either.
A notice names the neighbour and the number of its links, and the last line says so instead of OK:

```text
scripts/checks.json:1: [neighbours] notice: 12 link(s) and path(s) into example/shop-api were not checked, because /work/shop-api does not exist
docs-check: no finding in 92 files, but 12 link(s) and path(s) into missing neighbours were NOT checked
```

`-Neighbours` in a repository that names no neighbour, and a folder of `-NeighbourPath` that does not exist, end the run with exit code 2.

## Further folders of documents

A project can keep documents outside `docs/` where something else fixes their place, such as guides that a release holds under this path.
`documentation.folders` of the [configuration](010-text-checks.md#the-configuration) names such a folder.
The rules then read it like `docs/`: its pages need front matter and a date of the review, `covers` counts, a record stays as it was written, and the index lists the pages behind those of `docs/`.
Only the rule `numbering` leaves them out, because whatever fixes the place names the files too.
A folder without a document is an error, because a misspelled name would otherwise switch the check off without a word.

## The files that are treated differently

- The pages of `300-guides/`, `800-plans/` and `900-templates/` need no number.
- A document of the type `history` stays as it was written, so its dashes, sentences, lines and size are not checked.
- A translated Markdown file keeps the dashes of its language only when `documentation.exclude` of the [configuration](010-text-checks.md#the-configuration) names it, which takes it out of the whole documentation check.
- The front matter of a template is checked for its form and its required keys, and not for its values.
- The pages of a site in `docs/site/` may add the key `uid` and keys that start with an underscore, and they need no number.

## The waiver for a line

A line that must hold two sentences, such as a quotation, has a waiver above it:

```text
<!-- docs-check: allow-sentences - <reason> -->
```

## The markers of the index

The index lists each document with its title and summary between these two lines, and everything outside them is written by hand:

```text
<!-- docs-index:start -->
<!-- docs-index:end -->
```
