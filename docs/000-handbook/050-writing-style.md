---
title: Writing style and comments
type: rules
summary: British English, no em or en dashes, no semicolons in user texts and comments, directions and versions, the capitals of interface text, the spellings an identifier keeps, and when to comment.
audience: [agent, human]
covers: [scripts/DashRule.psm1, scripts/CommentSemicolonRule.psm1, scripts/UserTextSemicolonRule.psm1, scripts/UserTextLanguageRule.psm1, scripts/UserTextScriptRule.psm1, scripts/SentenceCaseRule.psm1]
last_reviewed: 2027-01-01
status: current
---

# Writing style and comments

These rules apply to documents, code comments, texts that users read, commit messages and pull requests.

## Language

1. **Write British English** (colour, behaviour, organise, dialogue, favourite).
   One variety everywhere keeps the text uniform and the spelling searchable.
2. **An identifier keeps its spelling.**
   A member of a framework, a package, a JSON name, a database name or a style property is spelled as its owner spells it, so a reader can match the code to the original.
   Do not rename such an identifier only to satisfy this rule.
3. **A translation follows the rules of its own language,** its punctuation and its dashes included, because its reader expects them.
   The dash check skips the message files of Russian, Ukrainian and Chinese.
   <!-- conventions-check: allow link-first-mention - The file can be missing -->
   A message file of another language that needs dashes is exempted under `conventions.exempt.dash` in `scripts/checks.json` ([configuration](../500-operations/010-text-checks.md#the-configuration)).
4. **Write short sentences in plain words, and address the reader as "you" where the text tells somebody what to do.**
   Many readers are not native speakers.

## No dashes

Never write an em dash (U+2014) or an en dash (U+2013) in code, comments, documents or texts that users read.
Use a full stop, a colon, a comma or parentheses, and a hyphen with a space on each side in a title (`Logs - Admin`).
Write a range with "to" (`5 to 10 minutes`).
The three characters look alike in most editors, so a search for one misses the others.
Find them with:

```bash
git grep -n -P "[\x{2013}\x{2014}]"
```

## No semicolons in texts and comments

1. **Never write a semicolon in a text that a user reads:** the interface, an exception message, a log message, the message of a diagnostic and the changelog.
2. **Write no semicolon in a comment either,** in any language, in the files of a build and in settings files such as [.editorconfig](../../.editorconfig) and the ignore files.
   The reason that a suppression carries is a comment too.
3. **Split the sentence with a full stop, or join its parts with a comma, a colon or a conjunction.**
   Do not swap the semicolon for a comma where that joins two sentences into one that reads worse.

A semicolon nearly always joins two statements that are easier to read apart.
Code may use one, and so may the code inside a comment (`<c>`, `<code>`, a backtick span), an `<example>` and an entity such as `&lt;`.
A document may use one, but two sentences on two lines are better.
The conventions check reports a semicolon in a comment, in a message and in an English language file, in [the files that it reads](../500-operations/010-text-checks.md#the-conventions-check).
The reviewer covers every other text, such as one that a view writes itself or one that is put together at run time.

## Places and versions

1. **A document never says "above" or "below" for another place in it, and a link names the heading that it means,** because a section moves and the direction is then wrong, and a reader follows a link at once.
   A table or an example of the same section is "this table" or "this example".
   The words stay where they describe something else, such as a comment above a function.
2. **A comment and a document name no version of the product that they describe,** because every release would otherwise ask for a change of the text.
   A measurement carries [its date](030-documentation.md#writing-rules) instead, and a link leads to the main branch of a source.
   These keep their version:

   - a requirement, and a fact that holds only up to or from a version
   - an example of a version number
   - the origin of copied code
   - a changelog, and a note on the releases of a dependency
   - the comment behind a pinned action, which the update of the pin changes too

## Interface text

These rules apply where the project has a user interface in English.

1. **Every text of the interface uses sentence case, titles and labels included,** as in "Check for updates", because Windows itself writes that way, and one form for every text needs no decision.
   The first word and names have a capital.
   A name is that of a product, of a feature that the program itself calls by a name, or of a key or a button of a controller, such as "Right Control", because the user looks for it as it is printed there.
   The one exception is the menu bar of the Mac, whose texts use Title Case like the menus of all programs beside it, and their keys start with `MacMenu`.
   The rule `sentence-case` of the [conventions check](../500-operations/010-text-checks.md#the-conventions-check) reads the labels where the project switches it on, and `conventions.names` in its settings lists the names.
2. **Capitals never serve as emphasis,** because a screen reader may spell them out.
   They stay in names and abbreviations.
   The style of a website may show a short label that nobody clicks, or a heading that names a category, in capitals, while its text stays in sentence case.
3. **An ellipsis is the single character `…` directly after the word,** so it never breaks across lines.
4. **A label is a noun or a short phrase without a colon, and a button names its action with a verb,** because short texts of one form are quick to read and easy to translate.
5. **A label, a button and an option end without a full stop, and a full sentence ends with one,** because the full stop tells the reader that the text is a sentence.
6. **The program speaks as "we" or by its name and never as "I".**
   "I" stands only where the user speaks, on a button or an option, so nobody has to guess who is meant.
7. **A text uses the active voice, and a contraction where it sounds natural,** because a text that names who does what is shorter, and one without any contraction sounds stiff.
8. **An error message says what happened and what the user can do now, in plain words and without blame,** because the user wants to get back to work.
   The text of an exception is never the message and stands at most below it as a detail.
9. **A text holds no slang, no metaphor and no abbreviation that we made up,** because not every reader knows it and a translator can only guess.
   A term that the users of the program know may stay.
10. **The project writes its exceptions into a page of its own,** for example names that copy the wording of another product, because a general page states no fact of a project.

## Comments

1. **A comment says only what the code cannot.**
   Write one for a non-obvious reason, a constraint or a workaround.
   Leave out a comment that repeats the code, a name, the name of a step in a workflow or a document, and delete it when you change the code around it, because a repeated statement goes stale.
   A documentation comment that the page of the language requires stays, such as the one above [a shell function](330-shell.md#functions), which has no signature that names its arguments, or the one of a public function, which the editor shows at every call.
2. **A comment never records why a step of a plan was taken.**
   That belongs in the commit message or the pull request, because the source outlives the plan.
3. **A suppression says why the finding does not apply, and carries its date.**
   The reviewer judges the reason, and the date says when to look again.
4. **A workaround names what it waits for,** the issue or the version that makes it unnecessary, so that somebody can remove it.
