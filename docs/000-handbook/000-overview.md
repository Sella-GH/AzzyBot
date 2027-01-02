---
title: Handbook overview
type: reference
summary: Which page of the handbook to read for which task, which document owns which kind of fact, and how the pages are numbered.
audience: [agent, human]
last_reviewed: 2026-12-27
status: current
---

# Handbook overview

The handbook holds the rules that every change to this repository follows, and this page says where to look first.
The commands and the hard rules in short are in [AGENTS.md](../../AGENTS.md), and the handbook pages own the full rules and their reasons.

## How the pages are numbered

| Number | Kind of page |
|---|---|
| Ends in 0, such as `050-` | A general rule page: it states no fact of this project |
| Ends in 5, such as `055-` | A page of this project: its own rules and its exceptions |

Where a page of the project disagrees with a general page, the page of the project wins and says which rule it changes and why.
The [documentation index](../README.md) lists every page, so it shows which language pages this repository has.

## What to read for which task

| Task | Read |
|---|---|
| Any change | [Working rules](010-working-rules.md), [code review](060-code-review.md) and the [documentation pass](030-documentation.md#after-every-change) |
| Add, rename or remove a document | [Documentation standard](030-documentation.md) |
| Write a text or a comment | [Writing style and comments](050-writing-style.md) |
| Commit, open a pull request or merge | [Commits and pull requests](040-commits-and-prs.md) and the [gate](010-working-rules.md#the-gate-and-the-push) |
| Write or move code | [Code layout](070-code-layout.md) and every page of the language or engine in the [documentation index](../README.md) |
| Write code for files, logs, error reports, background tasks, network addresses or test doubles | The page *Ready-made sources*, in a project that has it |
| Handle a secret, a host name, outside input or a vulnerability | [Security](080-security.md) |
| Write or change a workflow | The pages *Workflows* and *GitHub Actions*, in a repository on GitHub |
| Work on a Windows machine | [Working on Windows](200-windows-tooling.md) |
| Open or sort an issue | The page *Issues and labels* |
| Change a readme, a contributor guide, a security policy or an issue form | The page *Community files*, in a public repository |
| Move to a new major version of the platform | The page on that move |
| Write PowerShell | [PowerShell rules](170-powershell.md), [PowerShell code](300-powershell-code.md), [PowerShell tests](310-powershell-tests.md) and [PowerShell pitfalls](320-powershell-pitfalls.md) |
| Write a shell script or a Git hook | [Shell scripts](330-shell.md) |
| Write SQL, a migration or a call of sqlcmd | The page *SQL and databases*, in a project with a database |
| Write a Dockerfile, a Compose file or a workflow that builds an image | The page *Containers*, in a project with a Dockerfile |
| Change a page, a form or a style of a website | The pages *Web rules* and *Style sheets* and the page of the framework, in a project with a website |
| Change a window, its texts or its settings | The page *Interface rules* and the page of the toolkit, in a project with a window |
| Write a guide or change the documentation site | The page *Guides and the site*, in a project with a documentation site |
| Change the configuration of a server | The page *Servers*, in a project with a server |

A page that the table names without a link may be missing here, because the project does not need it.

## Where each kind of fact lives

A fact has one home, and every other document links to it ([one fact, one home](030-documentation.md#principles)).

| Fact | Home |
|---|---|
| Commands to restore, build, test and run | [Quick reference of AGENTS.md](../../AGENTS.md#quick-reference) |
| The hard rules in one line each | [Hard rules of AGENTS.md](../../AGENTS.md#hard-rules), each with a link to the page that owns it |
| A rule and its reason | The handbook page of its subject |
| How something works and why it is built that way | `docs/100-architecture/` |
| How to set up, build and test | `docs/200-development/` <!-- conventions-check: allow link-first-mention - The folder can be missing --> |
| How to do one task | `docs/300-guides/` |
| Tables of settings, options, files and dependencies | `docs/400-reference/` |
| What the checks and the releases do | [docs/500-operations/](../500-operations/) |
| A pitfall with its symptom and its cure | `docs/600-knowledge/` |
| A version, a severity or a setting | The configuration file itself, which a document links and never copies |
| What the project is and where a person starts | [README.md](../../README.md) |
| Which work is planned | The issues, and an open plan in `docs/800-plans/` |
