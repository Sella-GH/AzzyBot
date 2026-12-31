---
name: review-dependency-release
description: Review a release of a dependency of this repository (a package, an analyser, an SDK, a tool or a pinned GitHub Action) - read the notes of every version in the range, decide item by item what applies here, apply what fits and validate it. Use for a release notes link, a Dependabot pull request or the question what is new in a dependency.
---

# Review a dependency release

Input: a release notes page (a GitHub release, a changelog, a blog post) or just a dependency and a version, often with the pull request that brings it.
Output: what in that release matters to this repository, the changes that apply it, and a clear list of what does not apply and why.

The version bump is not the task: Dependabot and the tool pin check bring new versions, and they are usually merged first.
If the release is already installed, do not report the update as a finding, and go straight to what is new and changed since the version before it (step 1.4).
A new major version of the platform is not a dependency review: it follows the major move of the repository.
This skill covers the servicing releases and the updates after it.

All paths are relative to the root of the repository you work in.

## The profile

What is particular to this repository (commands, files, what it has and lacks) is in the profile, the reference `docs/400-reference/055-dependency-review.md` and the runbook `docs/500-operations/035-review-a-dependency-bump.md`.
Read both first, then the documents the `Scope` heading names (at least [AGENTS.md](../../../AGENTS.md)); their rules apply next to the handbook's.
When the profile is missing, say so in the report and do not guess its contents: run only the steps that need nothing of it (reading the release, the range, the classification by what the code shows) and report the others as not run.

A profile is a `reference` for the facts and a `runbook` for the commands and steps, with these `##` headings (`Placement` and `Workarounds` are in both); it leaves out a heading it has nothing for.

| Heading | Holds | Used in step |
|---|---|---|
| `Scope` | What is reviewed with this skill, what goes through another flow, the documents to read first | Before step 1 |
| `Where the release notes are` | Where the notes of each dependency are, above all those without a page of their own, and the command that lists the versions of a package | 1 |
| `Placement` | The commands that show where a dependency sits and which version is resolved, the files where versions are pinned, which dependencies move together, the commands for advisories and for deprecated packages | 1 |
| `Inventory` | The commands that find what the repository uses of a dependency | 2 |
| `What this repository does not have` | What the repository lacks and so settles many items at once | 2, 4 |
| `Workarounds` | The commands that list what the repository carries because of a dependency, and where the removal conditions are | 3 |
| `Apply` | The repository's own rules for new dependencies, text, configuration and the changelog | 5 |
| `Validation` | The commands the local check does not run, the comparison of the output, what the report names | 6, 7, 8, 9 |
| `Notes` | What earlier reviews taught about a dependency, if the repository keeps any | Notes |

## 1. Read the release and place the dependency

1. Read the page you were given in full.
   For a GitHub release, `gh release view <tag> -R <owner>/<repo>` returns the whole body, and `gh release list -R <owner>/<repo> -L 10` shows the neighbours.
   That page is the start, not the whole review: read every other release of the range too (1.4).
2. Find the dependency and the version the notes describe.
3. Place it with the commands of the profile's `Placement`.
   - **Direct dependency, release installed:** review it (2 to 9).
   - **Direct dependency, installed version older:** say so in one line.
     Review the notes anyway when asked, and update only on request, in the files and together with the dependencies that move with it, as the profile says.
   - **Transitive only:** usually nothing to apply.
     Look only for fixes of problems we have, for workarounds we carry because of it (3), for advisories and for a deprecation.
   - **Not used at all:** say so and stop.
4. **Review every version in the range, not only the proposed one.**
   The range runs from the version we had (exclusive) to the proposed one (inclusive).
   A breaking change, a deprecation, a new warning or a changed default in a release in between arrives with the update just as much as one in the last release, and a pull request that jumps several versions links only the newest notes.
   - The version we had is the installed one from step 3, unless the update is already merged; then it is the version before that merge:

     ```bash
     git log -p -G "<dependency or its version property>" -- <the files where versions are pinned>
     ```

   - List the versions in between from the releases or the changelog, or with the command of the profile.
     Pre-releases count only when the proposed version is one, or when the stable notes only point to them.
   - Read every one in full, oldest first, and keep the version each item came from for the report.
     Classify an item that a later release in the range reverts or changes by its final state.
     A range that crosses a major version also brings that major's migration guide.
   - A release without notes: compare its tag with the previous one (`gh api repos/<owner>/<repo>/compare/<previous>...<tag>`), or say that it has none.

## 2. Inventory what this repository uses of the dependency

Classify against the code as it is today, not against memory.
For each use, note the files, the options and the commands, with the profile's `Inventory`.
Also note what the repository does not have (`What this repository does not have`), because it settles many items at once: a feature that needs something the repository lacks does not apply, however convenient.

## 3. Look for workarounds the release may retire

Before reading feature by feature, list what we carry because of this dependency and check whether the release fixes it, with the commands of the profile's `Workarounds`.
Read each hit's reason: most name a removal condition or an issue, and a suppression whose justification links an issue, or a rule that is off because of an analyser bug, has a removal condition.
A workaround whose condition the release meets is the most valuable finding: remove it in its own change, and test what it protected.

## 4. Classify every item of the notes

Go through every section (highlights, features, fixes, performance, breaking changes, deprecations, security, known issues) of every release in the range and put each item in one group:

| Group | Meaning | What to do |
|---|---|---|
| **Automatic** | A fix or speed-up in something we use, a smaller output | Nothing; mention the relevant ones in one line |
| **Applicable** | A new API, option or rule that replaces our own code, a script step, a dependency or a workaround, or improves security, reliability, speed or size of something we have | Apply it (5) |
| **Needs action** | A breaking change, a deprecation, a changed default or severity, a new warning of the build, or a new finding of an analyser that touches our code or configuration | Fix it (5), even if nothing else applies |
| **Not applicable** | The feature is not used here, or it needs something the repository does not have | One short reason each |

Look hardest at two kinds of item: those that let us delete something (a hand-written helper, a dependency, a suppression, a workaround), and those that make a check stricter or looser without any change of ours (a new default rule, a changed severity).
Release notes are a summary: read the API itself before relying on a feature, in the documentation that the package ships or at the source of the release tag.
Check that a new API works with the way the project is published before planning around it, as the rules of its language say.

## 5. Apply

- One pull request per coherent change; a workaround removal is its own pull request.
  Keep unrelated clean-up out.
- A new dependency is a call-out in the pull request: add it where the profile says versions are pinned, check its licence and its own dependencies, and compare the output (7).
- Update the document that owns a fact that changes, and the changelog as the profile's `Apply` says.

## 6. Validate

Check the change as [the gate](../../../docs/000-handbook/010-working-rules.md#the-gate-and-the-push) of the repository asks.
Every build ends with 0 warnings: fix the findings of a new analyser release, or switch a rule off with the reason.
Then run what the local check does not, with the commands of the profile's `Validation`.
Report every command as passed, failed or not run.

## 7. Compare the output (when dependencies changed)

Build the output on the base branch and on the branch into separate folders, with the commands of the profile's `Validation`, compare the two dependency lists, and delete the folders afterwards.
Name the files that went out and came in, and the size change of the main file and of the whole output.

## 8. Look at the running program (when anything it does can change)

Where the repository has no test for what a dependency does at run time, check it in the running program as the profile describes, and read the output for exceptions.
When it cannot run here, say exactly what was not checked.

## 9. Report

One table with every item of every release in the range that touches this repository or could:

| Version | Item | Group | Why or what was done |
|---|---|---|---|

Then the pull request links, the validation results, the change of the output, the workarounds removed or still needed, anything left for a later release, and what the profile's `Validation` asks the report to name.
A release of the repository itself is a separate task: do not start one from this skill.

## Notes

What earlier reviews taught about a dependency goes into the repository's own notes where its profile lists them, one file per package or family, and a row in the profile's `Notes` table.
A note that holds for any project lies in the folder [notes/](notes/) beside this file, where there is one for the dependency.
Read only the files of the dependency under review.
