---
title: Shell scripts
type: rules
summary: How a Bash script and a Git hook are written - the version, strict mode, failures, exit codes, tests, variables, file names, output, comments, form and the checks.
audience: [agent, human]
last_reviewed: 2026-12-25
status: current
---

# Shell scripts

These rules apply to every `*.sh` file, every Git hook and every hook of a coding agent that is a shell script.
A code such as SC2292 names the check of [ShellCheck](#shellcheck) that reports a breach, and "(checked)" says that another step of the local check does.
A rule with neither is for the reviewer.

## The start of a script

1. **A script and a hook start with `#!/usr/bin/env bash`,** because this line takes the first Bash on the `PATH`, and `/bin/bash` on macOS stays at version 3.2.
2. **A script may use everything of Bash 4.4, and nothing newer without a check for it,** because older versions cannot carry the strict mode into `$(...)`.
   [What a computer needs](../500-operations/050-hooks.md#what-a-computer-needs) says how to get it.
3. **The first two commands switch on the strict mode,** because without it a failed command goes unnoticed:

   ```bash
   set -euo pipefail
   shopt -s inherit_errexit
   ```

   The second one keeps `set -e` on inside `$(...)`, where Bash otherwise switches it off (SC2311), and an old Bash stops there instead of halfway through the work.
   A test runner that has to go on after a failed case leaves out `-e` and the second line, and writes `|| exit 1` behind each command that it cannot go on without.
4. **A comment at the top says what the script does, how it is called and which variables it reads from outside,** because somebody who is about to run it reads that first.
5. **A script does one operation** ([one job per file](070-code-layout.md#one-job-per-file)).
6. **A script has LF line endings and mode `100755` in Git** (`git update-index --chmod=+x <file>`), because a shell fails on a CRLF first line and Git on Windows records a new file as not executable (checked).
7. **A file that other scripts source ends its name with `-common.sh` and has mode `100644`** (`git update-index --chmod=-x <file>`), because it does nothing when somebody starts it (checked).
   It has the first line too, which tells ShellCheck the language, and leaves the strict mode to the script that sources it.

## Failures

1. **A command whose output decides something stands on a line of its own before the decision,** because inside an argument or a test its failure is lost, and the empty text looks like a good result (SC2312):

   ```bash
   changes="$(git status --porcelain)"
   if [[ -z "${changes}" ]]; then
     printf 'Nothing changed\n'
   fi
   ```

   A loop reads from a variable or a file that was filled first and not from `< <(...)`.
   Where the failure does not matter, `|| true` says so.
2. **A function that stands in a condition ends each step that can fail with `|| return 1`,** because in an `if`, after `!` and before `&&` or `||` the strict mode is off for the whole function and everything that it calls (SC2310).
   ShellCheck reports the correct call too, which then gets a suppression with its reason.
3. **A script keeps the number of each background job (`$!`) and waits for each one by its number,** because a bare `wait` ends with 0 also after a job failed.
   A bare `wait` is for jobs whose result comes another way or does not matter.
4. **Never end a pipe with `grep -q` or another command that stops reading early.**
   Under `pipefail` the command before it can fail on the closed pipe, so the result depends on timing.
   Read the output into a variable first:

   ```bash
   out="$(<command>)"
   grep -q '<text>' <<< "${out}"
   ```

5. **A temporary file comes from `mktemp`, and the trap on `EXIT` that removes it stands right behind it,** because what stays behind can hold a download or a secret.
   The trap names no signal, because Bash runs it after Ctrl+C too, and a script that traps `EXIT` and `INT` together cleans up and then goes on.

   ```bash
   file="$(mktemp)"
   trap 'rm -f -- "${file}"' EXIT
   ```

6. **An error goes to standard error, and so do the findings of a check and the annotations of a workflow** (`printf '::error::<text>\n' >&2`), because the output of a script is often read by `$(...)`, where an error becomes part of the value.
   GitHub makes an annotation from either stream.
7. **Exit code 0 is success, 1 a failure and 2 a wrong call,** so that a caller can tell a wrong call from a finding.
   Another code up to 125 has its meaning in the comment at the top.
   Above 125 a script uses only 128 plus the number of a signal, because the shell gives the other codes a meaning of its own.

## Tests

1. **A test is `[[ ... ]]` and never `[ ... ]`,** because an unquoted variable is no danger in it (SC2292).
   A variable on the right side of `==` still has quotes, because it is a pattern without them (SC2053).
2. **Two texts are compared with `==`,** which cannot be taken for an assignment (SC2338), and with `!=` instead of a `!` in front of the test (SC2335).
3. **`-n` asks for a text and `-z` for an empty one,** because `[[ "${done}" ]]` is also true for `false` and `0` (SC2244).
4. **Numbers are compared in `(( ... ))`,** because `<` and `>` compare texts inside `[[ ... ]]`.
   Check a number from outside first, as with `[[ "${count}" =~ ^[0-9]+$ ]]`, because `(( ... ))` runs a command that hides in the value and takes an empty value for 0.
   Write `10#${count}` for a number that can start with a zero, because `010` is otherwise 8 and `08` an error.
5. **A counter goes up with `count=$((count + 1))`,** because `((count++))` ends the script when the count was 0.
6. **Every `case` has a branch `*)`,** which ends with an error, or is `*) ;;` where the rest is meant to pass (SC2249).
   A value that nobody thought of otherwise passes without a word.
7. **`command -v` finds a command,** because `which` is a program of its own that can be missing (SC2230).

## Variables

1. **A variable has quotes and braces, as in `"${name}"`,** because its value can hold a space, and `"$name_old"` reads another variable (SC2086, SC2248, SC2250).
   `$1`, `$?`, `$#` and the like have no braces, and inside `(( ... ))` a name stands alone.
2. **A script names each variable that it expects from outside at its top, with `: "${NAME:?}"`,** so that a missing value ends it before it did anything (SC2154).
   A variable that may be empty gets `${NAME?}`.
3. **Upper case is for constants and exported names, and every other variable is lower case,** so a reader sees which value can change.
4. **A constant is `readonly` right behind the line that sets it.**
   One that comes from a command is set first and made `readonly` on the next line, because `readonly NAME="$(...)"` hides a failure (SC2155).
5. **A variable of a function is `local`,** because it otherwise changes one of the same name outside.
   One that hands a result to the caller is named under `Globals:` in [the comment above the function](#functions).
6. **A list of arguments is an array,** because a text is split at every space, also inside a path:

   ```bash
   options=(--dry-run --verbose)
   rsync "${options[@]}" "${source}" "${target}"
   ```

7. **No `eval`,** because a value from outside would run as a command.
   A name that is chosen at run time is a `case`.

## Files and output

1. **`printf` writes every text, and `echo` none,** because `echo` prints nothing for the text `-n`, and shells disagree about a backslash (checked).
   The format stands in single quotes and a value goes in through `%s` (SC2059).
2. **`rm`, `mv`, `cp` and `ln` get `--` in front of a path from a variable,** because they read a name such as `-rf` as an option, and what they delete or replace is gone.
3. **`/dev/null` is never the target of a command that copies, moves or sets rights,** such as `cp`, `mv`, `install`, `chmod` or `chown`, also in a command that is typed by hand.
   Run as root, such a command changes the device for every account: after `sudo cp -p` onto it, no other account could write to it.
   Send output that nobody needs there with `> /dev/null`, and try such a command on a file from `mktemp`.
4. **A list of file names is separated by the zero byte,** because a name may hold a space and even a line break.
   `find -print0`, `git ... -z`, `sort -z` and `comm -z` write such a list, and `mapfile -d ''` or `read -r -d ''` reads it.
5. **`sort` of texts and `comm` run with `LC_ALL=C`,** because the order of letters otherwise depends on the language of the system, and `comm` needs both lists in the same one.
6. **A command reads a single file itself or through `<`,** and not from `cat`, which starts a program for nothing (SC2002).

## Functions

1. **A function in a file that other scripts source has a comment with headings, and so has every other one that is not both short and obvious,** because a shell function has no signature that names its arguments.
   This holds for the helpers of the tests too, and not for a test case, whose name says what it checks.
2. **The comment has this form, and a heading that does not apply is left out:**

   ```bash
   #######################################
   # Prints the name of the login.
   # Globals:
   #   LOGIN_FOLDER
   # Arguments:
   #   The file with the settings
   # Outputs:
   #   The name to standard output
   # Returns:
   #   1 when there is no login
   #######################################
   read_login() {
   ```

## Form

1. **[shfmt](https://github.com/mvdan/sh) formats every script, with two spaces for each level** (`-i 2 -ci -sr -bn`), so nobody spends time on the form, and a diff shows only what changed (checked).
   `pwsh scripts/Test-Shell.ps1 -Fix` writes its form into the files.
2. **A line of a script has at most 120 characters of code,** because a longer one hides its end in a review (checked).
   Break it before an operator such as `&&` or `|`, or with a backslash.
   A comment, a here-document, and one longer text, path or address at the end of its line stay whole, because a message in one piece can be searched for.
   A test, which is a file below a folder `tests`, has no limit, because its long names and expected texts would only be broken up.
3. **A file that another tool writes keeps the form of that tool,** such as the hooks of Git LFS, because the tool writes it again.
   `shell.exclude` of [the configuration](../500-operations/010-text-checks.md#the-configuration) names it.

## ShellCheck

1. **Every script passes [ShellCheck](https://www.shellcheck.net/) with all its optional checks,** because they find the failures that the strict mode misses.
   [The local check](../500-operations/030-local-check.md#the-general-steps) runs it with the pinned version, and a finding of any level fails.
2. **A finding is fixed in the code.**
   Where it does not apply, a comment above the line switches it off for that line, with [the reason and the date](050-writing-style.md#comments):

   ```bash
   # shellcheck disable=SC2310 # Each step of the function returns on its own (2026-12-25)
   if ! restore_backup; then
   ```
