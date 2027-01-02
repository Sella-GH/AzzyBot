---
title: Releases
type: runbook
summary: The version scheme, and how a release of AzzyBot is published and checked, how a failed run is repeated and how a fix reaches a release branch.
audience: [agent, human]
covers: [.github/workflows/release.yml, scripts/New-ReleasePlan.ps1, Directory.Build.props, CHANGELOG.md]
last_reviewed: 2026-12-28
status: current
---

# Releases

Use this runbook to release AzzyBot and to carry a fix to a release branch.
Follow it from the top and skip no check.
The rules behind it are in the [working rules](../000-handbook/010-working-rules.md#releases).

**Last run:** 2027-01-02, version 2.11.4 from `release/2.11.x`, every job passed at the first try, released without the trial on the real Discord.

## The version scheme

| Fact | Here |
|---|---|
| Scheme | Semantic versioning, `X.Y.Z`, with `-rc.N` or another suffix for a prerelease |
| Home of the version | `<Version>` in [Directory.Build.props](../../Directory.Build.props) |
| Tag | `v<version>` |
| Released from | `main`, or `release/<version>` |
| Dry run | No, because the next release replaces a wrong one |
| Published | A GitHub release with `<version>-docker.zip`, and the [images](045-images.md) on ghcr.io and Docker Hub |
| Third-party notices | None: no step writes a notices file |

The release workflow, [release.yml](../../.github/workflows/release.yml), takes the version from `Directory.Build.props` and the notes from the section `## <version> - <YYYY-MM-DD>` of [CHANGELOG.md](../../CHANGELOG.md).
It refuses to run when that section is missing or empty, or while `## Unreleased` still holds entries.
The images and the archive are built before the tag, and the release stays a draft until both are published and attested.

## Before you start

- The owner has decided this release ([reviews and merges](../000-handbook/010-working-rules.md#reviews-and-merges)).
- The environment `docker-hub` holds the secrets of [the CI page](005-ci.md#stored-secrets).
- A release that starts while [the weekly build](045-images.md#the-weekly-build) runs waits until it ends, because both move the same image tags.

## Cut a release branch

A release from `main` needs no branch.

1. Create the branch from `main`, or from the tag of the last release of an older line, and push it:

   ```bash
   git fetch origin --tags
   git switch -c release/<version> <origin/main, or the tag of that release>
   git push -u origin release/<version>
   ```

   **Expect:** the branch exists on GitHub.
   **Otherwise:** if it exists already, release from it and cut no new one.

The older branches are named `rel/<version>`, and the release workflow refuses them.
The tags up to `v2.11.1` hold an earlier release workflow, so a patch of one of those versions first needs the present workflow and its scripts on its branch.

## Release

1. Try the bot on a Discord server that is only for tests, because the [tests with the stand-in](../200-development/015-build-and-test.md#commands-against-a-stand-in-for-discord) never reach the real Discord and play no music.
   [Start the bot](../200-development/005-setup.md#run-the-bot) from the branch that you release, and then:

   - choose a suggestion for the option of `/core help` and send the command
   - join a voice channel, play a station with `/player play-mount` and end it with `/player stop`
   - use every command that the entries under `## Unreleased` of `CHANGELOG.md` name
   - at the end, use `/config reset-settings` and confirm it with its button, which deletes the settings of this server

   **Expect:** every command answers, the music plays, and the error channel stays empty.
   **Otherwise:** correct the cause in a pull request and repeat this step.
2. In a pull request, move the entries under `## Unreleased` of `CHANGELOG.md` into a new section `## <version> - <YYYY-MM-DD>` and raise `<Version>`.

   **Expect:** the pull request is merged.
   **Otherwise:** fix what the checks report in the same pull request.
3. Start the release on the branch:

   ```bash
   gh workflow run release.yml --ref <branch>
   ```

   **Expect:** every job passes, the tag `v<version>` exists, its release holds `<version>-docker.zip`, and both registries hold the image tags of the version.
   **Otherwise:** continue with [a failed release](#a-failed-release).

## A failed release

Never delete or move the tag, whatever the state is.

| What happened | What to do |
|---|---|
| The run failed before the tag | Correct the cause in a pull request and start the release again |
| The run failed after the tag, and the cause was outside the repository | Repeat it with `gh run rerun <run id> --failed`, within 30 days |
| The same, but a newer release came in between | Repeat all jobs with `gh run rerun <run id>`, because only then the image tags are planned again |
| The run failed after the tag, and the files or the workflow are wrong | Correct the cause and take the next version |
| ghcr.io has the images and Docker Hub does not | Repeat the failed jobs, which copy the images of the run and build nothing |

## Backport a fix

A fix lands on `main` first, and this carries it to a release branch.

1. Comment on the merged pull request, with nothing else on the first line:

   ```text
   /backport to release/<version>
   ```

   **Expect:** the workflow answers with a comment and opens a pull request against the branch.
   **Otherwise:** it comments the reason, usually a conflict, so do step 2.
2. Make the backport by hand:

   ```bash
   git switch release/<version>
   git pull
   git switch -c backport/<number of the pull request>-to-<version>
   git cherry-pick -x <commit of the fix on main>
   git push -u origin HEAD
   gh pr create --base release/<version>
   ```

   **Expect:** the pull request opens against the release branch and its checks start.
   **Otherwise:** resolve the conflicts and continue with `git cherry-pick --continue`, or write the fix anew for the branch when it does not fit.
3. Merge the pull request when its checks are green.

   **Expect:** another person has approved it, because the rules of the release branches ask for one approval and `main` asks for none.
   **Otherwise:** when nobody else can approve it, the owner decides whether an administrator merges it past the rule with `gh pr merge <number> --squash --admin`.

## Afterwards

1. Compare the files of the release with the ones of the run, and start the bot from the published image once.

   **Expect:** the command `/core stats info` names the new version.
   **Otherwise:** the release is wrong, so correct the cause and take the next version.
2. Bring the section of `CHANGELOG.md` from a release branch to `main`, so `main` keeps the whole history.

   **Expect:** `main` holds the section of the version.
   **Otherwise:** open a pull request that adds it.
3. Update the **Last run** line of this runbook.

   **Expect:** it names the date and what was run.
   **Otherwise:** none, because the line is a record only.
