---
title: Images
type: reference
summary: Where the container images of the bot are published, which tags they get, what the three image workflows do and what keeps an older release from moving a tag back.
audience: [agent, human]
covers: [.github/workflows/images.yml, .github/workflows/images-build.yml, .github/workflows/images-publish.yml, .github/actions/refuse-older-release/action.yml, .github/actions/build-metadata/action.yml, release.Dockerfile, release.alpine.Dockerfile, dev.Dockerfile, dev.alpine.Dockerfile]
last_reviewed: 2026-12-27
status: current
---

# Images

## Where they are

| Registry | Image | Holds |
|---|---|---|
| GitHub | `ghcr.io/sella-gh/azzybot` | Releases, `main` and `dev/` branches |
| Docker Hub | [`sellagh/azzybot`](https://hub.docker.com/r/sellagh/azzybot) | Releases and `main` |

Each tag names an image for `linux/amd64` and `linux/arm64`.
There are two variants, Ubuntu and Alpine, and every tag of the Alpine one ends in `-alpine`.
The same release or commit has the same digest on both registries.

## Tags

| Source | Tags | Configuration | Dockerfiles |
|---|---|---|---|
| A release | `X.Y.Z`, and the moving tags below | `Docker` | [release.Dockerfile](../../release.Dockerfile), [release.alpine.Dockerfile](../../release.alpine.Dockerfile) |
| A push to `main` | `dev` | `Docker-debug` | [dev.Dockerfile](../../dev.Dockerfile), [dev.alpine.Dockerfile](../../dev.alpine.Dockerfile) |
| A push to a `dev/**` branch | The name of the branch, with `-` for every character that a tag cannot hold | `Docker-debug` | `dev.Dockerfile`, `dev.alpine.Dockerfile` |

A stable release also moves these tags:

- `X.Y`, when no higher patch of that minor version has a tag in Git.
- `X` and `latest`, when no higher version has one.

A prerelease gets only its own tag.
No other branch publishes an image ([branches](../000-handbook/145-code-rules-of-azzybot.md#branches)).

## The workflows

| Workflow | What it does |
|---|---|
| [images.yml](../../.github/workflows/images.yml) | Starts on a push of code to `main` or a `dev/**` branch, names the tag and calls the two others |
| [images-build.yml](../../.github/workflows/images-build.yml) | Writes the commit, its date and the lines of code into the bot, builds both variants on a runner of each architecture and pushes each image to ghcr.io by its digest, with its provenance and list of components |
| [images-publish.yml](../../.github/workflows/images-publish.yml) | Joins the two architectures of a variant, tags the result on ghcr.io, copies it to Docker Hub and compares the digests |

[The release workflow](025-releases.md) calls the last two as well, and adds a signed build provenance to each variant.

An image with one architecture missing gets no tag.
The digests are kept as artifacts for 30 days, so failed jobs can be repeated without a new build.

## The guard against an older release

A repeat of the failed jobs keeps the tags that the run planned at its start.
When a newer release came in between, those tags would move back.
Each job that tags or publishes therefore runs [refuse-older-release](../../.github/actions/refuse-older-release/action.yml) first, which stops the run.
Repeat all jobs then, so the run plans its tags again.

## Entries without a tag on Docker Hub

Each image run on `main` replaces `dev` and `dev-alpine`.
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
