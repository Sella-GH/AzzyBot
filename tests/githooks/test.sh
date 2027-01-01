#!/usr/bin/env bash
# Tests the hooks of .githooks/ in throwaway repositories, through real git commit calls:
# pre-commit refuses a staged comment that records a plan step, a semicolon in an exception message, a dash in a text file, a Markdown file with a finding of the documentation check and an ignored file that was added by force,
# passes a clean file and a merge in progress, runs the project part and runs from a worktree.
# commit-msg refuses an AI attribution and a commit without the document that covers a file, and passes the reason for it.
# The tests of the other hooks, *.test.sh beside this file, run at the end.
set -uo pipefail

test_folder="$(dirname "${BASH_SOURCE[0]}")"
root="$(cd "${test_folder}/../.." && pwd)" || exit 1
# Without set -e a failed mktemp or cd would run every git command of this test in the checkout that started the test
work="$(mktemp -d)" || exit 1
trap 'rm -rf -- "${work}"' EXIT
failures=0

#######################################
# Compares a result with the expected one, and prints ok or FAIL.
# Globals:
#   failures, one more after a difference
# Arguments:
#   The description of the case
#   The expected value, mostly an exit code
#   The actual value
# Outputs:
#   The ok to standard output, the FAIL to standard error
#######################################
check() {
  if [[ "$2" == "$3" ]]; then
    printf 'ok: %s\n' "$1"
  else
    printf 'FAIL: %s (got %s, expected %s)\n' "$1" "$3" "$2" >&2
    failures=$((failures + 1))
  fi
}

#######################################
# Fails when the output of the last run does not hold a pattern.
# Globals:
#   failures, one more when the pattern is missing
#   work
# Arguments:
#   The pattern, a basic regular expression
#   What is wrong when it is missing
# Outputs:
#   The FAIL to standard error
#######################################
expect_output() {
  if ! grep -q -e "$1" "${work}/out"; then
    printf 'FAIL: %s\n' "$2" >&2
    failures=$((failures + 1))
  fi
}

#######################################
# Runs a command with its output in ${work}/out.
# Globals:
#   status, set to the exit code of the command
#   work
# Arguments:
#   The command and its arguments
#######################################
run() {
  status=0
  "$@" > "${work}/out" 2>&1 || status=$?
}

# A hook must be executable in the index, or git skips it
for hook in pre-commit commit-msg; do
  entry="$(git -C "${root}" ls-files -s ".githooks/${hook}")"
  check "the executable bit of ${hook} is set in the index" 100755 "${entry%% *}"
done

# The hooks run from a copy of pre-commit and the scripts, because the project part needs files that the throwaway repository lacks
hooks="${work}/copy/.githooks"
mkdir -p "${hooks}"
cp -- "${root}/.githooks/pre-commit" "${root}/.githooks/commit-msg" "${hooks}/"
cp -R -- "${root}/scripts" "${work}/copy/scripts"
chmod +x "${hooks}/pre-commit" "${hooks}/commit-msg"

repository="${work}/repo"
git init --quiet --initial-branch=main "${repository}" || exit 1
cd "${repository}" || exit 1
git config user.name test
git config user.email test@example.test
git config commit.gpgsign false
git config tag.gpgsign false
git config core.autocrlf false
git config core.hooksPath "${hooks}"
printf 'one\n' > one.txt
git add --all
git commit --quiet --no-verify --message one

printf '// Kept for later, as the plan says: %s.\n' 'per step 3' > plan.cs
git add plan.cs
run git commit --message plan
check 'pre-commit refuses a staged plan-rationale comment' 1 "${status}"
expect_output 'plan-rationale' 'the output does not name the plan-rationale rule'

printf 'throw new System.InvalidOperationException("First; second.");\n' > text.cs
git add text.cs
git rm --quiet --cached plan.cs
rm plan.cs
run git commit --message text
check 'pre-commit refuses a semicolon in an exception message' 1 "${status}"
expect_output 'user-text-semicolon' 'the output does not name the user-text-semicolon rule'

printf '// A clean comment.\n' > text.cs
git add text.cs
run git commit --message clean
check 'pre-commit passes a clean staged file' 0 "${status}"

printf '1\342\200\2233\n' > range.txt
git add range.txt
run git commit --message range
check 'pre-commit refuses a staged en dash in a text file' 1 "${status}"
expect_output ': dash:' 'the output does not name the dash rule'
git rm --quiet --cached range.txt
rm range.txt

printf '# Read me\n\nOne \342\200\224 two.\n' > README.md
git add README.md
run git commit --message readme
check 'pre-commit refuses a staged Markdown file with an em dash' 1 "${status}"
expect_output '\[dash\]' 'the output does not name the dash rule'

printf '# Read me\n\nOne, two.\n' > README.md
git add README.md
run git commit --message readme
check 'pre-commit passes a clean staged Markdown file' 0 "${status}"

printf 'private/\n' > .gitignore
mkdir private
printf '// Kept for later, as the plan says: %s.\n' 'per step 3' > private/plan.cs
printf '# Notes\n\nOne \342\200\224 two.\n' > private/notes.md
git add .gitignore
run git commit --message ignore
check 'pre-commit does not read an ignored file that is not staged' 0 "${status}"
git add --force private/plan.cs
run git commit --message private
check 'pre-commit refuses an ignored file that was added by force' 1 "${status}"
expect_output 'private/plan.cs:1: plan-rationale' 'the output does not name the ignored file'
git rm --quiet --cached private/plan.cs
git add --force private/notes.md
run git commit --message private
check 'pre-commit refuses an ignored Markdown file that was added by force' 1 "${status}"
expect_output 'private/notes.md:3: \[dash\]' 'the output does not name the ignored Markdown file'
git rm --quiet --cached private/notes.md
rm -r private

printf 'printf "from the project\\n"\nexit 3\n' > "${hooks}/pre-commit-project"
printf 'two\n' > two.txt
git add two.txt
run git commit --message two
check 'pre-commit refuses when the project part fails' 1 "${status}"
expect_output 'from the project' 'the project part did not run'
printf 'exit 0\n' > "${hooks}/pre-commit-project"
run git commit --message two
check 'pre-commit passes when the project part passes' 0 "${status}"
rm -- "${hooks}/pre-commit-project"

git switch --quiet --create other
printf 'other\n' > other.txt
git add other.txt
git commit --quiet --message other
git switch --quiet main
git merge --quiet --no-commit --no-ff other
printf '// Done %s.\n' 'per the plan' > merged.cs
git add merged.cs
run git commit --message merge
check 'pre-commit skips a merge in progress' 0 "${status}"

mkdir -p side-trees
git worktree add --quiet side-trees/side -b side
(
  cd side-trees/side || exit 1
  printf '// Done %s.\n' 'per the plan' > side.cs
  git add side.cs
  git commit --message side
) > "${work}/out" 2>&1
status=$?
check 'pre-commit runs in a worktree' 1 "${status}"
expect_output 'plan-rationale' 'the worktree output does not name the plan-rationale rule'

printf 'three\n' > three.txt
git add three.txt
run git commit --message 'Add a file' --message 'Co-Authored-By: Claude <noreply@anthropic.com>'
check 'commit-msg refuses an AI attribution' 1 "${status}"
expect_output 'names an AI tool' 'the output does not name the attribution'

mkdir -p docs scripts
printf '{ "documentation": { "commit": true } }\n' > scripts/checks.json
printf -- '---\ntitle: Page\ntype: guide\nsummary: A page.\naudience: [agent, human]\ncovers: [three.txt]\nlast_reviewed: 2020-01-01\nstatus: current\n---\n\n# Page\n\nText.\n' > docs/page.md
git add docs scripts
git commit --quiet --no-verify --message page
printf 'four\n' > three.txt
git add three.txt
run git commit --message 'Change a file'
check 'commit-msg refuses a commit without the document that covers its file' 1 "${status}"
expect_output 'docs/page.md: covered files changed' 'the output does not name the document'
# shellcheck disable=SC2016 # The written script expands the parameter, not this one (2026-12-24)
printf 'printf "the project got %%s\\n" "$1"\nexit 4\n' > "${hooks}/commit-msg-project"
run git commit --message 'Change a file' --message 'Documentation: none needed - the page does not name the value'
check 'commit-msg refuses when the project part fails' 1 "${status}"
expect_output 'the project got .*COMMIT_EDITMSG' 'the project part did not get the message'
rm -- "${hooks}/commit-msg-project"
run git commit --message 'Change a file' --message 'Documentation: none needed - the page does not name the value'
check 'commit-msg passes a commit whose message gives the reason' 0 "${status}"

for file in "${root}"/tests/githooks/*.test.sh; do
  bash "${file}" || failures=$((failures + 1))
done

if ((failures > 0)); then
  printf '%s failure(s).\n' "${failures}" >&2
  exit 1
fi
printf 'ok: githooks\n'
