---
title: Guides and the site
type: rules
summary: How the guides and the hand-written pages of the DocFX site differ from other documents, with their addresses, versions, links, images, alerts, tabs and code blocks.
audience: [agent, human]
covers: [docs/site/docfx.json, docs/site/toc.yml]
last_reviewed: 2026-12-27
status: current
---

# Guides and the site

These rules complete the [documentation standard](030-documentation.md) for the guides in `docs/300-guides/` and the pages in `docs/site/`.
A person who uses the project reads them on the site that [DocFX](https://dotnet.github.io/docfx/) builds, and [Build the documentation site](../200-development/010-documentation-site.md) shows how to look at a change there.

## Places and addresses

1. **`docs/site/` holds the settings of the site and the few pages that belong to no guide,** such as its home page, because everything else there is generated.
   They have the type `guide` or `reference`, and follow the front matter and the writing rules like every document.
   A page that includes a file with `[!INCLUDE]` takes its `#` heading from that file.
2. **Every page of `docs/300-guides/` is published, so it is written for a person who uses the project.**
   A guide for contributors belongs into `docs/200-development/`, because it would mislead such a reader.
3. **The site shows a guide at `/guides/<name>.html`, and the name never changes after its first publication,** because readmes, issues and released versions link that address and nobody can correct them all.
   `docs/site/docfx.json` maps the folder to the address.
4. **A new guide goes into the menu `docs/site/toc.yml` in the same change,** because DocFX builds a guide outside the menu without a warning and no reader finds it.
   [The local check](../500-operations/180-documentation-site.md#the-steps) fails until the guide is there.
5. **An image lies in `docs/300-guides/images/` and is linked relatively,** because the same link then works on GitHub and on the site.

## The version that a guide describes

1. **A guide names the version from which something holds when no release has it yet,** such as "From version 2.4 on", when the site is published with each merge to `main`.
   Its reader uses a released version, and would otherwise look for a setting that is not there.
2. **The version stays in the text after the release,** because a reader with an older version needs it as long as that version is in use.
3. **A site that is published only with a release needs no such note,** because its guides and the released version belong to the same commit.

## Links

1. **A readme and a community file link a guide by its address on the site,** because only the site shows its tabs, its alerts and its menu.
   A new guide answers there after the next publication of the site.
2. **A guide links another guide by its relative path,** such as `[Set up the server](set-up-the-server.md)`.
   DocFX turns the path into the address, and the build fails when the file is missing.
3. **A guide links a file that the site does not build by its absolute address on GitHub,** another document included, because its relative path leads nowhere on the site, and the build fails.

## Alerts, tabs and code

1. **Each sentence of an alert stands on a line of its own that starts with `> `,** because GitHub and DocFX both render that form.
   The first sentence names the hazard ([writing rules](030-documentation.md#writing-rules)), and the second one gives the reason or the safe way.
2. **A tab group has one heading for each tab, such as `# [Bash](#tab/bash)`, and ends with a line `---`,** which is [the syntax of DocFX](https://dotnet.github.io/docfx/docs/markdown.html).
   Without the last line the rest of the page becomes a part of the last tab.
3. **A tab has the same id on every page,** because the site then keeps the choice of the reader.
   The ids are `bash` and `powershell` for a command, `configuration` and `code` for a setting, and names such as `net10` for a framework.
4. **A code block, an alert and a tab group stand directly under the heading of a step and not inside a list,** because one wrong space of the indent breaks them.
   A short list for actions that need only text is allowed inside a step.
