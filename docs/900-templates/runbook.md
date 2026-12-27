---
title: <Carry out one operation>
type: runbook
summary: <One sentence of at most 200 characters that says which operation this carries out and when it is needed.>
audience: [agent, human]
covers: [<workflows, scripts or settings that this runbook uses>]
last_reviewed: <YYYY-MM-DD>
status: current
---

# <Carry out one operation>

<One or two sentences: when to run this and what it changes.>
Follow it from the top and skip no check.

**Last run:** <YYYY-MM-DD and where, or "Not tried yet (<YYYY-MM-DD>)">.

## Before you start

- <Permissions, tools and state that the operation needs.>

## Steps

1. <What to run:>

   ```bash
   <command>
   ```

   **Expect:** <what you should see.>
   **Otherwise:** <what to do, or where to stop and ask.>

2. <The next step, in the same form.>

## Undo

<How to go back when a step fails, or from which step on there is no way back.>

## Afterwards

- <What to check, clean up or record once the operation is done.>
