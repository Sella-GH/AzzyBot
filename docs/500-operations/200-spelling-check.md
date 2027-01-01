---
title: The spelling check
type: reference
summary: What Test-BritishSpelling.ps1 reads, its parameters and its word list, the names that it leaves out, and how a file, a word or a line gets an exception.
audience: [agent, human]
covers: [scripts/Test-BritishSpelling.ps1, scripts/BritishSpelling*.psm1, scripts/british-spelling.json, scripts/CommentText.psm1]
last_reviewed: 2027-01-01
status: current
---

# The spelling check

[scripts/Test-BritishSpelling.ps1](../../scripts/Test-BritishSpelling.ps1) reports American spelling, against the rule to [write British English](../000-handbook/050-writing-style.md#language).
It reads each file that differs from the base as a whole, so it also reports a word that was there before the change.
A finding is printed as `<path>:<line>: british-spelling: '<word>' is American, write '<word>'`.

| Parameter | Meaning |
|---|---|
| `-Path` | A checkout, by default the current directory |
| `-Base` | The commit or branch to compare with, as for the conventions check |
| `-All` | Every file |

The words are in [scripts/british-spelling.json](../../scripts/british-spelling.json).
Some count only in some kinds of files or only in comments, because elsewhere they are a keyword, and its `nonEntries` are left out on purpose.

## What the spelling check reads

| File | Text |
|---|---|
| Markdown | The prose and the HTML comments, without code, the targets of links, a link text that is the path of its target, the attributes of HTML tags except `alt` and `title`, and the values of `covers` and `superseded_by` |
| `.txt` | The whole file |
| `.cs` | The comments and the string literals, without the code of interpolation holes and without the key or category that an attribute of serialisation, configuration, routing or suppression takes first |
| A PowerShell script and a hook under [`.githooks/`](../../.githooks/) | The comments and [the messages that the semicolon rule reads](010-text-checks.md#the-messages-that-the-semicolon-rule-reads) |
| A single-file component of the web | The comments, the text of the template and its plain `label`, `title`, `description`, `placeholder`, `help` and `alt` attributes, and each string of a script that holds two words |
| A view of an interface | The comments and the attributes that hold a text for people |
| `.resw` in a folder `en` or `en-gb`, or with the suffix `.en-gb` | Each `<value>` and `<comment>` of a text entry |
| `.resx` without a language in its name, or with the suffix `.en` or `.en-GB` | The same, and the comments |
| `en.json` and `en-gb.json` or `en_gb.json` below a folder `locales` | The string values, never the keys |
| Every other file whose [comments are read](../../scripts/CommentText.psm1) | The comments |

Other languages and `en-us` are not read, because they are no British English.
Licences, notices about the work of others and `CODE_OF_CONDUCT.md` are not read, because they keep the wording of their authors: `LICENSE.md`, `OFL.txt`, `THIRD-PARTY-NOTICES.md`, `ThirdPartyNotices.txt` and each `.txt` file in a folder whose name ends with `licences` or `licenses`.
Neither are build output, generated files, migrations, `artifacts/`, `tests/fixtures/`, lock files, minified files and binary files.

An identifier keeps its spelling, so these are left out too:

- in a comment, a backtick span, `<c>`, `<code>`, `<example>`, the value of `cref`, `name`, `langword` and `href`, and the name after `.PARAMETER`
- the header of a `.resx` file that the designer writes, and in [`.editorconfig`](../../.editorconfig) the first `##` line of a block, which quotes the title of a rule
- a word of an address or a path, a member or a file name (`value.color`), a variable, an option (`--color`), a placeholder, a value (`color="primary"`) and a command such as `Initialize-Module`

## A name that the spelling check reports

**Never apply the suggestions without reading each line.**
A string of code can hold a name that another program reads: `"Authorization"` is a header of HTTP, `"center"` is a tag of HTML, and others name a folder or a key, alone or in a longer text such as an expected log line.
With another spelling the request, the page or the path fails, and no compiler reports it.
The check cannot tell such a name from a text for people, so its finding warns for every string of code in place of a plain suggestion.
Such a name keeps its spelling and gets one of [the exceptions](#exceptions-of-the-spelling-check), with its reason.

## Exceptions of the spelling check

`spelling.exclude` of the [configuration](010-text-checks.md#the-configuration) takes whole files out, and `spelling.allow` keeps some words in some files.
A single line carries a waiver, on the line itself or the one above it:

```text
conventions-check: allow british-spelling - <reason>
```

A waiver without a reason silences nothing, and the conventions check reports it.
