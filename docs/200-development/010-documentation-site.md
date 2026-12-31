---
title: Build the documentation site
type: guide
summary: Build the DocFX site from docs/site/ and the guides on this machine, and view it in a browser before a change is merged.
audience: [agent, human]
covers: [docs/site/**, scripts/LocalCheckDocfx.psm1]
last_reviewed: 2026-12-27
status: current
---

# Build the documentation site

Use this guide to see how a change of a guide, of the menu or of a documentation comment reads on the site before it is merged.
[The documentation site](../500-operations/180-documentation-site.md) describes the settings and the workflow, and [Guides and the site](../000-handbook/510-guides-and-the-site.md) the rules for the pages.

## Before you start

<!-- conventions-check: allow link-first-mention - The file can be missing -->
- Install the .NET SDK that `global.json` names.
- Restore the tools once in each clone.
  <!-- conventions-check: allow link-first-mention - The file can be missing -->
  `.config/dotnet-tools.json` pins DocFX, so every machine builds with the same version:

  ```bash
  dotnet tool restore
  ```

## Steps

### Generate the reference

Only a library has this step, and only a change of its code or of its comments needs it again.
Build the library first, because DocFX loads the analysers that the build writes and warns without them:

```bash
dotnet build <project file of the library> -c Release
```

Delete the pages of an earlier run, because the site would still show a type that no longer exists:

```bash
rm -f docs/site/api/*.yml docs/site/api/.manifest
```

Then write the new pages into `docs/site/api/`:

```bash
dotnet docfx metadata docs/site/docfx.json --warningsAsErrors
```

### Build the site

```bash
dotnet docfx build docs/site/docfx.json --warningsAsErrors
```

The site is then in `docs/site/_site/`.

### View the site

Serve it, and open `http://localhost:8080` in a browser.
Ctrl+C stops the server:

```bash
dotnet docfx serve docs/site/_site
```

## Check the result

Each command of DocFX ends with `Build succeeded` and `0 warning(s)`.
A link to a missing file or heading, a wrong xref link and a menu entry without a page are warnings, so they fail the build.

[The local check](../500-operations/030-local-check.md) runs the same commands, and also finds a guide that the menu does not name:

```bash
pwsh scripts/Invoke-LocalCheck.ps1 -Part site
```

Git ignores the generated pages and `_site/`, so `git status` shows no change after a build.

## Related

- [Publish the documentation site](../500-operations/190-publish-the-documentation-site.md)
- [The documentation of DocFX](https://dotnet.github.io/docfx/)
