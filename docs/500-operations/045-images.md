---
title: Images
type: reference
summary: Where the container images of the bot are published, which tags they get, what the image workflows and the weekly build do and what keeps an older release from moving a tag back.
audience: [agent, human]
covers: [.github/workflows/images.yml, .github/workflows/images-weekly.yml, .github/workflows/images-build.yml, .github/workflows/images-publish.yml, .github/actions/refuse-older-release/action.yml, .github/actions/build-metadata/action.yml, ubuntu.Dockerfile, alpine.Dockerfile]
last_reviewed: 2026-12-28
status: current
---

# Images

## Where they are

| Registry | Image | Holds |
|---|---|---|
| GitHub | `ghcr.io/sella-gh/azzybot` | Releases, `main` and `dev/` branches |
| Docker Hub | [`sellagh/azzybot`](https://hub.docker.com/r/sellagh/azzybot) | Releases and `main` |

Each tag names an image for `linux/amd64` and `linux/arm64`.
There are two variants, from [ubuntu.Dockerfile](../../ubuntu.Dockerfile) and [alpine.Dockerfile](../../alpine.Dockerfile), and every tag of the Alpine one ends in `-alpine`.
The same release or commit has the same digest on both registries.

## Tags

| Source | Tags | Configuration |
|---|---|---|
| A release | `X.Y.Z`, and the moving tags below | `Release` |
| A push to `main` | `dev` | `Debug` |
| A push to a `dev/**` branch | The name of the branch, with `-` for every character that a tag cannot hold | `Debug` |

A stable release also moves these tags:

- `X.Y`, when no higher patch of that minor version has a tag in Git.
- `X` and `latest`, when no higher version has one.

A prerelease gets only its own tag.
No other branch publishes an image ([branches](../000-handbook/145-code-rules-of-azzybot.md#branches)).

## The workflows

| Workflow | What it does |
|---|---|
| [images.yml](../../.github/workflows/images.yml) | Starts on a push of code to `main` or a `dev/**` branch, names the tag and calls the last two |
| [images-weekly.yml](../../.github/workflows/images-weekly.yml) | Starts every week and by hand, and calls the last two for [the newest release](#the-weekly-build) |
| [images-build.yml](../../.github/workflows/images-build.yml) | Builds both variants, which get the commit, its date and the lines of code as build arguments, on a runner of each architecture and pushes each image to ghcr.io by its digest, with its provenance and list of components |
| [images-publish.yml](../../.github/workflows/images-publish.yml) | Joins the two architectures of a variant, tags the result on ghcr.io, copies it to Docker Hub and compares the digests |

[The release workflow](025-releases.md) calls the last two as well, and adds a signed build provenance to each variant, as the weekly build does.

An image with one architecture missing gets no tag.
The digests are kept as artifacts for 30 days, so failed jobs can be repeated without a new build.

## The weekly build

An image never changes after its build, so [images-weekly.yml](../../.github/workflows/images-weekly.yml) builds the newest stable release again every Wednesday at 03:41 UTC, and whenever somebody starts it:

```bash
gh workflow run images-weekly.yml
```

- It builds the commit of the release, so the bot itself stays the same.
  The workflow files are those of `main`.
- The final stage builds on the newest image of the tag that its `FROM` line names, whose digest the commit would otherwise keep.
  The build stage keeps its digest, because it does not ship.
- The result gets every tag of the release, also `X.Y.Z`, so those tags name a new digest each week.
  Each variant gets a signed build provenance, which names the run of `main` that built it.
- While the newest release has no `ubuntu.Dockerfile` and `alpine.Dockerfile` whose stage `runner` pins its base image, the run builds nothing and passes with a notice.
  2.11.2 is such a release.
- A run waits for a run of [release.yml](../../.github/workflows/release.yml) and the other way round, because both are in the concurrency group `release`.
  [images.yml](../../.github/workflows/images.yml) moves only the tags of branches, so it needs no turn.

Never repeat the jobs of a failed run after a newer one has passed, because they would move the tags back to the older images.
Start a new run instead.

A run that fails is red and GitHub sends its notification, as for every scheduled workflow.
It keeps failing until somebody acts in these cases:

- Git has the tag of a higher version than the newest published release, so [the guard](#the-guard-against-an-older-release) stops it.
  Finish that release, or take the next version.
- The release no longer builds, for example because Microsoft replaced the file of its package source, whose checksum the Dockerfile of the release holds.
  Release a new version.

## The guard against an older release

A repeat of the failed jobs keeps the tags that the run planned at its start.
When a newer release came in between, those tags would move back.
Each job that tags or publishes therefore runs [refuse-older-release](../../.github/actions/refuse-older-release/action.yml) first, which stops the run.
Repeat all jobs then, so the run plans its tags again.

## Entries without a tag on Docker Hub

Each image run on `main` replaces `dev` and `dev-alpine`, and each weekly build the images of the newest release.
The old index with its four entries stays on Docker Hub without a tag, so about 10 entries for each run.
Nothing removes them by itself, because that needs a token with delete rights in GitHub, which could also delete a released image.
They are removed by hand, and only entries that no tag needs: an image of a tagged index has no tag of its own.

## Check an image

```bash
docker buildx imagetools inspect ghcr.io/sella-gh/azzybot:<tag>
docker buildx imagetools inspect sellagh/azzybot:<tag>
gh attestation verify oci://ghcr.io/sella-gh/azzybot:<version> --repo Sella-GH/AzzyBot
```

The first two name the same digest.
The third applies to a release, whose image carries a signed build provenance.
