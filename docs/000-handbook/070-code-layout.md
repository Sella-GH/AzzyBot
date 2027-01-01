---
title: Code layout
type: rules
summary: What one file holds and that it does one job, how folders and files are named, where tests and shared helpers live, how many tests a behaviour has, and how a resource is released.
audience: [agent, human]
last_reviewed: 2027-01-01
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
   A test has the name and the folder of what it tests, below [tests/](../../tests/) or beside the file where the language expects it there, so nobody has to search for it.
2. **A helper that several test files use sits at the top of the folder that it serves,** instead of being copied.
3. **Data that a test compares byte by byte is marked `-text` in [.gitattributes](../../.gitattributes),** after every broader rule for the same extension, because Git otherwise changes its line endings.
   Never edit such a file in a tool that changes line endings or encodings.

### Only the tests that are needed

A test costs time in every run and work in every change of its code, so one that finds nothing new only slows both down.

1. **A test is needed when it fails for a mistake that no other test finds.**
   A mistake that a compiler, an analyser or a check already reports needs none.
2. **A behaviour is tested once, at the lowest level that can show it.**
   A test of a higher level shows that the parts work together, and does not repeat the cases of the parts.
3. **Cases that differ only in their data are one test with a list,** and the list has one case for each way through the code and each limit, because a further value takes the same way.
4. **Whoever adds a test first reads the tests of the same code,** and in the same change extends, merges or deletes those that the new one makes unnecessary, because nobody comes back for them later.
5. **A test is deleted when its behaviour is gone, or when another test fails for the same mistake.**
   Put the mistake into the code and see the other test fail, because two tests that look alike can still find different mistakes.
   Try a missing value, an empty one and one of the wrong kind as well as a wrong number, because these are the mistakes that a deleted case found alone most often.
   Before a case about the comparison of two values goes, leave the value out on both sides and see whether another test still fails, because one mistake at a time never shows this.
   The pull request names each deleted test, except for a behaviour that is gone, with the test that finds its mistake now.
6. **Each key feature keeps one plain test whose name says that the normal case works,** also when another test fails for the same mistake.
   When it passes and others fail, the reader sees at once that the feature works and only a special case is broken.

## Shared helpers

1. **A helper lives in the lowest place that everything using it can reach,** and no higher, because a helper in a shared place is a promise to everyone ([shared code](010-working-rules.md#shared-code)).
2. **A helper that is kept although a library exists says why,** next to the code or in a table of the project, so the search is not repeated.

## Resources

A resource that must be released before the code after it gets a block of its own: the block that the language has for it, or `try` and `finally`.
Without the block it is held to the end of the function, where a file is still locked or a connection still open when the next step needs it.
