---
title: Code layout
type: rules
summary: What one file holds and that it does one job, how folders and files are named, where tests and shared helpers live, and how a resource is released.
audience: [agent, human]
last_reviewed: 2026-12-24
status: current
---

# Code layout

These rules say what one file holds and where it lives, in every language, so a reader can predict where a behaviour is.

## One job per file

1. **A file does one job and has no line limit.**
   A file whose parts serve separate concerns is split into separate files, whatever its size, and a small file with two jobs is split as well.
   A file that keeps growing usually holds a second job, and a reader no longer finds where a behaviour lives.
   No tool measures a job, so the review checks it.
2. **What one file holds depends on the language:**

   | Language | One file holds | A second job goes |
   |---|---|---|
   | PowerShell | A script: one operation. A module: the functions of one job. A test file: the tests of one script or module | Into one module for each job |
   | Shell | One operation | Into a script, and a helper that two scripts use into a file that both source |
   | GitHub Actions | A workflow: one stage. An action: one step | Steps that several workflows share into a reusable workflow or a composite action |

   The page of every other language says it for its own files.

3. **A generated file is exempt,** because its generator decides its shape and nobody edits it by hand.

## Names and folders

1. **A file is named after what it holds,** in the spelling that its language expects: `Verb-Noun` with an approved verb for a PowerShell script, and lower case with hyphens for a shell script.
   A reader then finds a thing by its name.
2. **A file that shell scripts source ends in `-common.sh`,** so its kind shows where it is called.
3. **A helper is named for its topic, never `Helpers`, `Misc` or `Common` alone,** because such a file attracts everything that has no home.
4. **A folder names the area of the product that its code serves,** so a reader who knows the area finds the code.
   Whether the area is the first level or stands below a folder for the kind of file is in the pages of the language.
5. **No empty folder and no folder for a single planned file,** because it promises something that is not there.

## Tests

1. **The tests mirror the code.**
   A test has the name and the folder of what it tests, below `tests/` or beside the file where the language expects it there, so nobody has to search for it.
2. **A helper that several test files use sits at the top of the folder that it serves,** instead of being copied.
3. **Data that a test compares byte by byte is marked `-text` in `.gitattributes`,** after every broader rule for the same extension, because Git otherwise changes its line endings.
   Never edit such a file in a tool that changes line endings or encodings.

## Shared helpers

1. **A helper lives in the lowest place that everything using it can reach,** and no higher, because a helper in a shared place is a promise to everyone ([shared code](010-working-rules.md#shared-code)).
2. **A helper that is kept although a library exists says why,** next to the code or in a table of the project, so the search is not repeated.

## Resources

A resource that must be released before the code after it gets a block of its own: the block that the language has for it, or `try` and `finally`.
Without the block it is held to the end of the function, where a file is still locked or a connection still open when the next step needs it.
