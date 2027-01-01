---
title: Working on Windows
type: reference
summary: Pitfalls of a Windows workstation and their solutions - line endings, Git Bash paths, the executable bit, signed commits, texts for GitHub, containers and screenshots.
audience: [agent, human]
last_reviewed: 2027-01-01
status: current
---

# Working on Windows

Each entry names what goes wrong and what to do instead.

## Files and line endings

- **`sed -i` in Git Bash turns CRLF into LF.**
  Use the edit function of the editor or `perl -pi -e`, and check the file with `file <path>`.
- **A checkout on a runner has LF** where [.gitattributes](../../.gitattributes) does not ask for another ending, and its paths are case-sensitive.
  A script that reads files handles both endings.
- **Git records a new script without the executable bit,** and it then fails elsewhere with "Permission denied".
  [Set it in Git](330-shell.md#the-start-of-a-script).
- **`tar` reads `C:` in a path as the name of a remote host.**
  Use a relative path or `--force-local`.
- **A deep folder exceeds the length limit of a path.**
  `git config core.longpaths true` lifts it for Git.

## Git Bash

- **An argument that starts with `/` is rewritten into a Windows path.**
  Write an option with a hyphen (`-p:<name>=<value>`, not `/p:`), and leave out the leading slash of a `gh api` path.
  `MSYS_NO_PATHCONV=1` turns the rewriting off for one command, such as `docker run` with a mounted folder.
- **An argument that starts with a relative path and holds a path with a drive later is taken for a list of paths.**
  In `pwsh -Command "./scripts/a.ps1 S:/a.md"` the colon becomes a semicolon, as in `S;\a.md`.
  PowerShell ends the command there and runs the rest as one of its own, so the script gets a wrong path, and Windows can open the file in Notepad.
  Start a script with `pwsh -File`, and give each path as an argument of its own.
- **`/tmp` is not `C:\tmp`.**
  A path inside a script is not rewritten, so pass paths as arguments.
- **An inline script can lose its backslashes** on the way to another program.
  Write it into a file and run the file.
- **A command that waits for input hangs without a message.**
  Close its input with `< /dev/null`.
- **Git Bash puts its own folders in front of the `PATH` that it gets,** except when `usr\bin\bash.exe` is started directly without `-l`.
  Set the `PATH` inside Bash for a stand-in of a program that it has itself, such as `chown`, because that works with every start.
- **A heredoc and `< /dev/null` on one command leave the input empty,** because the last redirection wins.

## Git and GitHub

- **`git log --format=%G?` prints `N` for a commit that is signed with SSH** when no file of allowed signers is set.
  Look for a `gpgsig` block in `git cat-file -p HEAD` instead.
- **`gh pr view --json body` prints a JSON object.**
  Add `--jq .body` to get the text.
- **PowerShell reads the output of a program as a list of lines.**
  [Join them and write the text](320-powershell-pitfalls.md#files) before you pass the file to `--body-file`.
- **A GraphQL error of `gh pr create` or `gh pr merge` is often temporary.**
  Look whether the command took effect, then repeat it once.

## Programs

- **The `bash` that PowerShell finds first can be the one of WSL,** which does not read Windows paths.
  Start the one of Git by its full path.
- **A commit in GitHub Desktop fails with `execvpe(/bin/bash) failed`,** because the Git inside it has no `bash`, and Windows then starts the one of WSL.
  [Put the one of Git for Windows in front of it](../500-operations/050-hooks.md#what-a-computer-needs).
- **A screenshot of a window is cut off on a scaled display** when the program that takes it does not know about the scaling.
  Call `SetProcessDpiAwarenessContext(-4)` in it first, because Windows otherwise tells it scaled numbers.
  Then set the size of the window in device-independent pixels times `GetDpiForWindow / 96`, because an aware program counts in real pixels, and capture the rectangle that `GetWindowRect` returns.
