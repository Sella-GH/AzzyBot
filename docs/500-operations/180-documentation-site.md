---
title: The documentation site
type: reference
summary: The files and settings of the DocFX site, its icon, its steps in the local check with the project module, the workflows that publish it, and the tests that compile the C# blocks of a library.
audience: [agent, human]
covers: [docs/site/**, scripts/LocalCheckDocfx.psm1, .github/workflows/site.yml, .github/workflows/site-on-merge.yml, tests/CodeRules.GuideBlocks/**]
last_reviewed: 2026-12-27
status: current
---

# The documentation site

[DocFX](https://dotnet.github.io/docfx/) builds the site from the guides in `docs/300-guides/` and the pages in `docs/site/`, and a workflow publishes it to GitHub Pages.
[Build the documentation site](../200-development/010-documentation-site.md) shows how to view it, and [Publish the documentation site](190-publish-the-documentation-site.md) what the owner sets on GitHub.

## The files

| File | Content |
|---|---|
| `.config/dotnet-tools.json` | The pinned version of DocFX <!-- conventions-check: allow link-first-mention - The file can be missing --> |
| `docs/site/docfx.json` | The [settings](#the-settings) |
| `docs/site/toc.yml` | The menu, with every guide in the order of reading |
| `docs/site/index.md` | The home page. The one of a library includes the readme of its package |
| `docs/site/icon.svg` | The [logo and the icon](#the-icon) |
| `docs/site/api/index.md` | The start page of the reference, in a library |
| `docs/300-guides/images/` | The images of the guides |
| `docs/site/_site/`, `docs/site/api/*.yml` and `docs/site/api/.manifest` | Generated, and ignored by Git |

## The settings

`docs/site/docfx.json` belongs to the project, and [the reference of DocFX](https://dotnet.github.io/docfx/reference/docfx-json-reference.html) lists every key.

| Key | Value | Why |
|---|---|---|
| `metadata` | The project file, one target framework and the folder `api` | Only a library has it. The reference shows one framework, so take the newest one |
| `build.content` | The pages of `docs/site/`, and `docs/300-guides` with `dest` set to `guides` | It gives a guide its address `/guides/<name>.html`, which never changes |
| `build.resource` | The icon and the images | DocFX copies only the files that it names |
| `build.template` | `default` and `modern` | The template `modern` has a dark and a light look and fits a phone. It builds on `default` |
| `_appName`, `_appTitle`, `_appFooter` | The name of the project | Without them the site shows an empty name, and a footer about DocFX |
| `_appLogoPath`, `_appFaviconPath` | `icon.svg` | Without them the site shows the logo of DocFX |
| `_enableSearch` | `true` | The search runs in the browser and needs no server |
| `_lang` | `en-GB` | It sets the language of each page, which a screen reader and a search engine read |
| `pdf` | `false` | A PDF file of the site needs a browser in the build |

### The icon

The icon is an open book in one colour, which can be read on the light and the dark look.
A project with an icon of its own replaces `docs/site/icon.svg` with it.
Keep the name, or change `_appLogoPath`, `_appFaviconPath` and the entry under `build.resource` with it.
The name `logo.svg` is taken, because the template writes a file of that name.

## The steps

[LocalCheckDocfx.psm1](../../scripts/LocalCheckDocfx.psm1) holds the steps that [the project module](030-local-check.md#the-project-module) puts into [the local check](030-local-check.md):

| Function | What it runs | Fails when |
|---|---|---|
| `Invoke-DocfxRestoreStep` | `dotnet tool restore` | A tool cannot be restored |
| `Invoke-DocfxMetadataStep` | The release build of the project file in `-Project`, which compiles everything again because a project that is up to date hides its warnings, then `dotnet docfx metadata` after the pages of an earlier run are deleted | The build or DocFX has an error or a warning |
| `Invoke-DocfxBuildStep` | `dotnet docfx build` | DocFX has an error or a warning, such as a link to a missing file or heading, or a wrong xref link. It also fails when `docs/site/toc.yml` does not name a guide |

Each one takes the context and the log of the action.
They run in this order, and only a library has the second one.

### The project module for the site

Add this to [scripts/LocalCheckProject.psm1](../../scripts/LocalCheckProject.psm1):

```powershell
Import-Module (Join-Path $PSScriptRoot 'LocalCheckDocfx.psm1')

# In Part
@{ Name = 'site' }

# In Path
@{ Pattern = '.config/dotnet-tools.json', 'docs/300-guides/*', 'docs/site/*'; Part = 'site' }

# In Step
@{
    Name = 'Site tools'
    Part = 'site'
    Action = { param($Context, $Log) Invoke-DocfxRestoreStep $Context $Log }
}
@{
    Name = 'Site'
    Part = 'site'
    Action = { param($Context, $Log) Invoke-DocfxBuildStep $Context $Log }
}
```

A library has the reference between the two steps:

```powershell
@{
    Name = 'Site reference'
    Part = 'site'
    Action = { param($Context, $Log) Invoke-DocfxMetadataStep $Context $Log -Project 'src/Sample/Sample.csproj' }
}
```

It also has a second rule for the guides, with the part that runs the .NET tests, because a change of a guide alone would otherwise compile none of its C# blocks:

```powershell
@{ Pattern = 'docs/300-guides/*'; Part = 'build' }
```

- The path rule also names every other file that a page of the site includes, such as the readme of the package.
  In a library it names the source of the library and its build files too, because the reference is made from them.
- The name of the part is `site`, because [the workflow](#the-workflow) asks for it.
- `Publish` names `site.yml` and, where it exists, `site-on-merge.yml`, so [neither may use a cache](110-form-of-a-workflow.md).

## The workflow

[.github/workflows/site.yml](../../.github/workflows/site.yml) runs the part `site` of the local check, so a site that the check refuses is never published.
Then it publishes `docs/site/_site/` to GitHub Pages in the environment `github-pages`.
It starts by hand or from another workflow, and who calls it depends on the project:

| Project | Who calls it | Why |
|---|---|---|
| An application | `.github/workflows/site-on-merge.yml`, on each push to `main` that changes a guide or the site | A correction reaches the reader at once, and [a guide names the version](../000-handbook/510-guides-and-the-site.md#the-version-that-a-guide-describes) of what is not released yet |
| A library | Its release workflow, after the package is published | The reference shows exactly the released version |

- `site-on-merge.yml` has the event `push` in `Trigger` of the project module.
- Two runs never publish at the same time, and of the waiting ones only the newest stays, because it holds everything of the older ones.
- The site shows one version.
  A project with several release branches therefore calls the workflow only from the newest one, because a fix of an older version would otherwise replace the newer pages.

The job of a release workflow looks like this:

```yaml
  site:
    name: Site
    needs: publish
    permissions:
      contents: read
      pages: write # the deployment to GitHub Pages
      id-token: write # the identity that GitHub Pages checks
    uses: $/.github/workflows/site.yml
```

## The tests of the C# blocks

A library compiles the C# blocks of its guides and of its readme, and the page *Guides of a library* has the rules for them.

| Files | Job |
|---|---|
| `tests/CodeRules.GuideBlocks/` | Finds the blocks of a Markdown file and compiles each one. It knows nothing of the library <!-- conventions-check: allow link-first-mention - The folder can be missing --> |
| `tests/CodeRules.GuideBlocks.Tests/` | The tests of that code <!-- conventions-check: allow link-first-mention - The folder can be missing --> |
| `tests/Documentation.Tests/` | Belongs to the project: the files to read, the frameworks with the ids of their tabs, and the placeholders |
