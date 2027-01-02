---
title: The pinned tools
type: reference
summary: What the pin of a tool holds, in which file it stands, where the local check takes the tool from, and what to look at when a pin moves.
audience: [agent, human]
covers: [scripts/LocalCheckTools.psm1, scripts/Pinned*.psm1, scripts/ToolPin.psm1, scripts/Update-ToolPin.ps1, scripts/tool-pins*.json]
last_reviewed: 2027-01-02
status: current
---

# The pinned tools

[The local check](030-local-check.md) runs each of its tools in one fixed version, so that every machine reports the same.

## The pins

[scripts/tool-pins.json](../../scripts/tool-pins.json) names the version of each tool, and for a downloaded one the SHA-256 of its download for Windows, Linux and macOS, on x64 and Arm.
A download is a zip, a tar.gz or the program itself.
It comes from the release on GitHub, or from the address under `download` when the publisher has a server of its own, and `checksums` then names the list of the SHA-256 there.
For a PowerShell module it names the SHA-256 of its package in the PowerShell Gallery.
The image of [the script tests on Linux](080-script-tests-on-linux.md) is pinned by the digest of all its architectures, with its tag as the version.
A pin with `line` stays on that line of versions, as `oldest-powershell` does for [the script tests on Linux](080-script-tests-on-linux.md#the-oldest-powershell).
The tools of one profile are in `scripts/tool-pins-<profile>.json`, a tool that two profiles need has a file with its own name, and a project adds its own in `scripts/tool-pins-project.json`, both in the same form.
A name in two of these files is an error.

A machine that prepares the tools and images of the local check leaves out a pin whose `localCheck` is `false`.
Two kinds of pins have this value:

- **No step of the local check uses it,** such as the image of a trial that somebody starts by hand, because it would only take up space there.
- **A step uses it on some systems only, and the machine that prepares the local check is none of them,** such as an image that exists for x64 only when that machine has an Arm processor, because the download would fail there or bring what cannot run.
  The step itself still gets the tool from the pin where it runs.

## Where a tool comes from

A program on `PATH` that reports the pinned version is used as it is, unless its pin has `onPath` set to `false`.
Otherwise the copy in the [folder of the tools](030-local-check.md#the-folders) is used, and a missing one is downloaded.
A download whose checksum differs is deleted, and the step fails.
A missing module goes into [the module folder of the current user](020-powershell-check.md#the-pinned-modules) instead of the folder of the tools.
The folder of a tool has its version and the start of the checksum in its name, so a corrected checksum downloads it again.

## Move a pin

[scripts/Update-ToolPin.ps1](../../scripts/Update-ToolPin.ps1) moves a pin to another version and writes the checksums.
For a module it writes the SHA-256 only when the downloaded package has the SHA-512 that the PowerShell Gallery publishes for it.
Review a new version before you move its pin, because a checksum only says that a download is the pinned one.
A new version of ShellCheck can bring new optional checks, which are on at once, so correct what they find in the same change.
A new version of shfmt can format a script differently, so run `scripts/Test-Shell.ps1 -Fix` in the same change.
A pin in `scripts/tool-pins.json` or in the file of a profile moves only with `-General`.
The pins of this project are in `scripts/tool-pins-project.json`, a file that is missing where the project pins no tool of its own.
