---
title: Issues and labels
type: rules
summary: The six issue types, the four general area labels, and the GitHub relationships that link related issues, with their commands.
audience: [agent, human]
covers: [scripts/Find-UntypedIssue.ps1, scripts/UntypedIssue.psm1]
last_reviewed: 2026-12-26
status: current
---

# Issues and labels

These rules apply to every issue and pull request, for coding agents and people alike.

## Types

1. **Every issue, open or closed, has exactly one issue type.**
   The type says what the issue is, so a list can be filtered without reading the titles.

   | Type | For |
   |---|---|
   | `Feature` | Something new a user can use, or a change to how the product behaves for a user |
   | `Bug` | Something that behaves wrong: a crash, a wrong result, a failed start |
   | `Refactor` | Restructuring code, workflows or scripts without changing what they do |
   | `Docs` | Writing, restructuring or checking documents |
   | `Dependencies` | Updating, replacing or working around packages, tools, actions and SDKs, a security advisory and the move to a new major version of the platform included |
   | `Task` | Any other piece of work, such as the set-up of the repository or a release |

   [Find-UntypedIssue.ps1](../../scripts/Find-UntypedIssue.ps1) lists the open issues and those closed in the last 30 days that have no type, and it ends with an error when there is one.
   `-ClosedDays` changes the days, and `-Repository <owner>/<name>` reads another repository than that of the checkout:

   ```bash
   pwsh scripts/Find-UntypedIssue.ps1
   ```

   Run it when you plan issues and when you close a session, because nothing else reports an issue that was opened without a type.

2. **Pick the type by the main purpose, and set it with the labels when the issue is created,** because an issue without them is found by nobody who filters:

   ```bash
   gh issue create --type <type> --label <area>
   ```

3. **An issue that will not be done is closed with GitHub's reason,** *not planned* or *duplicate*, not with a label, because the reason shows in every list.

## Labels

1. **A label says where the work is, never what it is,** which the type says.
2. **An issue and a pull request both get every area they touch,** so a search by area finds the discussion and the change.
3. **These four labels always exist,** because every product has this work, whatever its parts are:

   | Label | For | Applied by |
   |---|---|---|
   | `area-ci` | The local check, the workflows, the pins and the releases | The update bot for actions, hand |
   | `area-dependencies` | Updates of packages, tools, actions and SDKs | The update bot, hand |
   | `area-docs` | The handbook, the documents and the readmes | Hand |
   | `area-tests` | The tests, their data and their helpers | Hand |

4. **The labels for the parts of the product are listed in a page of the project,** in the same form.
   A new label goes into the repository with its description and into that table in one step, because a label that no table explains is used differently by everyone.

## Relationships

1. **Link related issues with GitHub's relationships, not only with a mention in the text.**
   The link shows in the side bar and survives an edit of the text.
   Set them when the issue is created, and later whenever its text names another issue.

   | Relationship | Use it when |
   |---|---|
   | Parent and sub-issue | A larger task is split into parts, or a part is split out of an issue |
   | Blocked by | An issue can only start or land after another |
   | Relates to | Two issues share a finding, an area or a cause, and neither waits for the other |
   | Duplicate | An issue covers what another already does: close it as a duplicate of that issue |

2. **An issue has one parent.**
   A second issue that covers it gets a *relates to* link, because GitHub allows only one parent.
   A sub-issue needs no *blocked by* link to its parent, since the parent already waits for it.
3. **Set a relationship with `gh`, or with the GraphQL mutation where `gh` has no option for it:**

   | Relationship | With `gh` | Mutation |
   |---|---|---|
   | Parent and sub-issue | `gh issue edit <parent> --add-sub-issue <number>` | `addSubIssue` |
   | Blocked by | `gh issue edit <number> --add-blocked-by <other number>` | `addBlockedBy` |
   | Relates to | No option (`gh` 2.108, 2026-12-26) | `addRelatesTo` |
   | Duplicate | `gh issue close <number> --duplicate-of <other number>` | `closeIssue` with `stateReason: DUPLICATE` and `duplicateIssueId` |

   A mutation takes the ID of an issue and not its number:

   ```bash
   gh issue view <number> --json id --jq .id
   gh api graphql -f query='mutation($issue: ID!, $other: ID!) { addRelatesTo(input: {issueId: $issue, relatedIssueId: $other}) { clientMutationId } }' -f issue=<id> -f other=<other id>
   ```
