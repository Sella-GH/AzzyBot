---
title: Containers
type: rules
summary: How a Dockerfile chooses, pins and builds its images, which user and rights a container gets, how a published image is kept up to date, and what a Compose file for users holds.
audience: [agent, human]
last_reviewed: 2026-12-25
status: current
---

# Containers

These rules apply to every Dockerfile and every Compose file, and to the workflows that build an image.
Rules about a published image do not bind the image of a development container, which only the people who work on the project use.

## Base images

1. **An image that a build or a workflow uses has its tag and its digest** (`<image>:<tag>@sha256:<digest>`), because a tag can point to another image tomorrow.
   Dependabot raises both in a `FROM` line, and an image in a `docker run` line of a workflow is raised by hand.
2. **A tag names the version and the system, and all stages use the same system,** because the system behind a short tag changes with a new version and has other packages then.
   The version still has support, and `latest` is never used.
3. **An app that needs cultures or time zones takes the variant `extra` of an Alpine image,** which brings both.
   An app that installs packages on Ubuntu takes the full image, because the small variants have no package manager.
4. **A Dockerfile starts with `# syntax=docker/dockerfile:1`,** the newest stable version of the syntax.
   A feature of the `labs` channel can change or go without a warning.

## Stages and layers

1. **A published image has a build stage and a final stage that holds only the runtime and the app,** and each stage has a name.
   The image then carries neither the SDK nor the sources.
2. **Variants of one image are stages of one file,** and the build chooses one with `target`.
   A second Dockerfile is only for another distribution, because two nearly equal files drift apart.
3. **What changes rarely comes first:** system packages, then the files that the restore needs, then the restore, then the sources.
   A changed layer makes every later one build again, and one early `COPY ./ ./` undoes the cache without an error.
4. **An `ARG` stands directly above the first instruction that uses it,** because every `RUN` below it depends on its value.
5. **Project files are copied with a pattern and `COPY --parents`,** never as a list, because somebody forgets to add the next project to it.
6. **An app of .NET is built with `dotnet restore` and one `dotnet publish --no-restore`.**
   `publish` builds by itself, and options that stand in two commands drift apart.
7. **A `COPY` into the final stage has `--link`,** so that its layer stays valid when the base image changes.
8. **`COPY` is for files, and `ADD` only for a download with a checksum,** because `ADD` also unpacks an archive, which nobody sees in the line.
9. **`WORKDIR` has an absolute path and replaces `cd`,** so each line shows where it works.
10. **`ENTRYPOINT` and `CMD` are JSON lists** (`ENTRYPOINT ["./App"]`).
    In the other form a shell starts the app and passes no signal on, so the container is killed after the waiting time and the app cannot end cleanly.
11. **No cache mount holds packages of NuGet.**
    A runner on GitHub starts with an empty one each time, and the layer of the restore saves the download already.
12. **A repository whose Dockerfile copies the whole folder has a `.dockerignore`** with the history of Git, the output folders and every file that may hold a secret, because the copy otherwise puts them into a layer.

## Packages and downloads

1. **`apt-get update` and `apt-get install` stand in one `RUN`,** with `--no-install-recommends`, and the package lists do not stay in the image.
   An `update` in a layer of its own is taken from the cache, and the build then installs old packages.
   A cache mount for the lists keeps them out of the image too.
2. **Each package stands on a line of its own, in alphabetical order,** so nobody adds one twice and a diff shows which one came or went.
3. **A package of the system has no version,** because a distribution removes the old version when it publishes a fix, and the build would fail then.
4. **Only the final stage upgrades its packages, and a release builds that stage without the cache** (`no-cache-filters` of the build action).
   A fix of the distribution can be there before the next base image has it, and a cached upgrade is an old one.
   The build stage does not ship, so it needs none.
5. **A download that is published under a version has a fixed version and a checksum,** because whoever controls the address controls what runs in the build.
   An address whose content the maker replaces, such as a key ring or an installer, gets a comment that says so.

## Users, rights and secrets

1. **A container runs as a user without rights,** because a fault in the app otherwise acts as root.
   An image of .NET uses the user that it brings.
2. **The final stage of a published image names its user by number,** for .NET with `USER $APP_UID`, because only a number shows without a start that it is not root.
   A development container keeps the name that its tools expect.
3. **The files of the app belong to root, and the app writes only into folders that are mounted for its data,** so that a fault in it cannot replace the program.
4. **A build gets a secret only through `RUN --mount=type=secret`,** never through `ARG`, `ENV` or `COPY`.
   These stay in the image and its history, and a published image cannot be taken back.
5. **An image declares no `VOLUME`.**
   Data behind a forgotten mount would go into a volume without a name, which nobody finds after an update.
   The guide and the Compose file name the folders instead.

## Published images

1. **The newest release is built again every week, from the commit of that release and on the newest base image of the same tag.**
   An image never changes after its build, so it collects every fault that is found later.
   The digest in the commit would keep the old runtime, so the workflow passes the present one of the final stage as a build context.
   A run that fails reports itself, because nobody watches a schedule.
2. **A published image has provenance of the highest level and a list of its contents** (`provenance: mode=max` and `sbom: true`), so that a user sees which commit it comes from and a scanner finds a faulty package.
   Provenance shows the values of the build arguments, which is one more reason to keep secrets out of them.

## Compose files

1. **The file for users is complete, and a variant for development is an override that holds only the differences.**
   A user needs one file and one command, and two full copies drift apart.
2. **A Compose file for users names the major version of an image and no digest,** because nobody would update the digest on their computers.
3. **No password stands in a Compose file, also not as an example.**
   A published default password is one that attackers know.
   Each one comes from a file that the user creates, through `secrets:`.
4. **A variable that the user has to set stops the start with a message when it is missing** (`${NAME:?<what to do>}`), and every other variable has a default.
   Compose otherwise puts an empty text in its place and only warns.
5. **A service that needs a database waits for its health check** (`condition: service_healthy`), because a database that runs may not accept connections yet.
   The check asks over the network, for PostgreSQL with `pg_isready -h 127.0.0.1`, because the temporary server of the first start already answers without it.
   It has a [`start_period`](https://docs.docker.com/reference/dockerfile/#healthcheck) that is longer than the slowest start, because failures count from the first second otherwise, and Compose gives up the services that wait as soon as the container is unhealthy.
   A long period costs nothing, because the first success ends it.
6. **Every service drops all rights with `cap_drop: [ALL]`, adds back the ones that it needs with a comment, and sets `no-new-privileges`.**
   The default rights are more than nearly every program needs.
7. **No service uses `privileged`, the network of the host, a changed `seccomp` profile or the socket of Docker.**
   Each of them gives a fault in the container the whole server, so an exception has a comment with its reason.
8. **A Compose file has networks of its own, the one of a database is internal, and a port is published only when somebody outside needs it,** because a published port is open to the whole network and not only to the host.
9. **The data of a database lies in a volume with a name, and its image names the major version.**
   A newer major version cannot read the old files, so it comes with a guide for the move.
10. **A file that a container only reads is mounted with `read_only: true` and `create_host_path: false`.**
    Docker otherwise creates a folder in the place of a missing file, and the error does not name the cause.
11. **A service that runs all the time has `restart: unless-stopped`,** so it comes back after a restart of the server and stays off when the user has stopped it.
12. **Every service sets the logging driver `local`,** because the default never turns a log over and fills the disk.

```yaml
services:
  app:
    image: <image>:<major version>
    user: ${CURRENT_UID:?Set CURRENT_UID in the file .env, for example to 1000:1000}
    restart: unless-stopped
    cap_drop: [ALL]
    security_opt: ["no-new-privileges:true"]
    logging:
      driver: local
    depends_on:
      db:
        condition: service_healthy
```

## Checks

**`docker build --check` reports nothing for any Dockerfile.**
[The local check](../500-operations/030-local-check.md#the-general-steps) runs it when a Dockerfile changes, so a Dockerfile is named `Dockerfile` or `<name>.Dockerfile`.
It reads the file without building it, and finds the shell form of `ENTRYPOINT` and a build argument that looks like a secret, among others:

```bash
docker build --check -f <path of the Dockerfile> .
```

The [review](060-code-review.md#baseline) checks the other rules, and a change of a Compose file is started once with an empty and once with an existing volume.
