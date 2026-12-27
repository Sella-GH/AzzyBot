# Pinned GitHub Actions

These notes cover the actions of the workflows, which are pinned to a full commit SHA with the version in a comment.

## Where the notes are

- An action has its notes in the releases of its repository.
  A major version often only raises the version of Node, which the action then needs from the runner.
- `github/codeql-action` brings its own CodeQL.
  The version is in `src/defaults.json` of the pinned commit, and a CodeQL that is pinned elsewhere moves with it.

## What to check

1. Compare the SHA with the tag, because the comment alone proves nothing:

   ```bash
   gh api repos/<owner>/<repository>/commits/<tag> --jq .sha
   ```

2. Read the difference of `action.yml` between the two tags.
   It shows a new or renamed input, a changed default and a new version of Node, also when the notes do not.
3. Look for a new permission or another use of the token.
   The code of the action runs with that token.
4. Say which workflows use the action and did not run.
   A pull request starts only its own workflows, so a release workflow is untested until somebody starts it.
