#!/usr/bin/env bash
# Tests .claude/hooks/refuse-check-bypass.sh with the tool calls that an agent sends: the ways past the Git hooks are refused, and everything else passes without an answer.
# Every single-quoted text that the test judges is a command for the hook and nothing for this shell to expand.
# shellcheck disable=SC2016
set -uo pipefail

test_folder="$(dirname "${BASH_SOURCE[0]}")"
root="$(cd "${test_folder}/../.." && pwd)" || exit 1
hook="${root}/.claude/hooks/refuse-check-bypass.sh"
failures=0
count=0
results="$(mktemp)" || exit 1
trap 'rm -f -- "${results}"' EXIT

#######################################
# Prints the tool call for a command, as one line of JSON.
# Arguments:
#   The command
#######################################
call() {
  local text="$1"
  text="${text//\\/\\\\}"
  text="${text//\"/\\\"}"
  text="${text//$'\n'/\\n}"
  text="${text//$'\t'/\\t}"
  printf '{"session_id":"x","tool_name":"Bash","tool_input":{"command":"%s","description":"git commit --no-verify"}}' "${text}"
}

#######################################
# Judges one command in the background, with at most eight at once.
# Globals:
#   count, the number of the commands so far
#   results, the file that collects the wrong answers
# Arguments:
#   The expected answer, deny or pass
#   The command
#######################################
answer() {
  judge "$1" "$2" >> "${results}" &
  count=$((count + 1))
  if ((count >= 8)); then
    wait -n
  fi
}

#######################################
# Gives one command to the hook and prints a line when the answer is wrong.
# Globals:
#   hook
# Arguments:
#   The expected answer, deny or pass
#   The command
# Outputs:
#   The FAIL to standard output, which the caller collects in a file
#######################################
judge() {
  local output status=0 actual=pass
  output="$(call "$2" | bash "${hook}" 2>&1)" || status=$?
  case "${output}" in
    '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"'*'"}}') actual=deny ;;
    '') ;;
    *) actual="the output ${output}" ;;
  esac
  if ((status != 0)) || [[ "${actual}" != "$1" ]]; then
    printf 'FAIL: %s (%s, exit code %s, expected %s)\n' "$2" "${actual}" "${status}" "$1"
  fi
}

while IFS= read -r command; do
  answer deny "${command}"
done << 'EOF'
git commit --no-verify
git commit -m "a text" --no-verify
git commit -m 'a; text' --no-verify
git commit --no-veri -m text
git commit -n -m text
git commit -anm "text"
git commit -sn
git commit "--no-verify" -m text
git commit '--no-verify' -m text
git commit --amend "--no-verify"
git commit -m "a text" '-n'
git commit --message "a text" "--no-verify"
git push "--no-verify" origin main
git rebase -m "--no-verify" main
git merge -m "a text" "--no-verify" other
git -C ../other commit --no-verify
git --git-dir .git commit -n
/usr/bin/git commit --no-verify
"C:\Program Files\Git\cmd\git.exe" push --no-verify
git add . && git commit -m text --no-verify
cd folder; git push --no-verify origin main
(git push --no-verify)
git merge --no-verify other
git rebase --no-verify main
git pull --no-verify
git am -n < patch
LANG=C git commit --no-verify
sudo env git commit --no-verify
if true; then git commit --no-verify; fi
bash -c "git commit --no-verify"
bash -lc 'git add . && git commit -n'
pwsh -NoProfile -Command "git push --no-verify"
eval "git commit --no-verify"
echo "$(git commit --no-verify)"x; git commit -n
git -c core.hooksPath=/dev/null commit -m text
git -c CORE.HOOKSPATH= commit
git --config-env=core.hooksPath=NONE commit
git config core.hooksPath /dev/null
git config --local core.hooksPath ""
git config set core.hooksPath other
git config --unset core.hooksPath
git config --unset-all core.hookspath
git config unset core.hooksPath
git config --global --remove-section core
GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0= git commit
$env:GIT_CONFIG_PARAMETERS = "'core.hooksPath='"; git commit
export GIT_CONFIG_COUNT=1; git commit
GIT_CONFIG_GLOBAL=other git push
timeout 60 git commit --no-verify
timeout -k 5 --signal=KILL 60s git push --no-verify
timeout --signal KILL --kill 5 60 git commit -n
sudo -uroot git commit -n
sudo -nu root git commit -n
git --attr-source HEAD commit -n
git commit -m $( (date) ) --no-verify
echo $(case x in x) git commit --no-verify;; esac)
git commit -m $( (if true; then case x in x) date;; esac; fi) ) --no-verify
git commit -m `date` --no-verify
git commit -m (Get-Date) --no-verify
git commit -m ((Get-Date).ToString('d')) --no-verify
git commit -m (Get-Date).ToString() --no-verify
git commit -m @(Get-Date) --no-verify
git commit -F <(date) --no-verify
git commit -m (git commit --no-verify)
git (Get-Verb) --no-verify; git commit -n
pwsh -File (Get-Item a.ps1) -Command "git commit -n"
if (git diff --quiet) then git commit -n; fi
if (Test-Path a) { git commit -n }
foreach ($a in $b) { git commit -n }
! (git commit -n)
time (git commit -n)
git() { command git commit -n; }
git () { command git commit -n; }
case git in (git) git commit -n;; esac
nice git commit -n
nice -n 10 git commit -n
nohup nice -n10 git commit -n
echo text | xargs git commit -n -m
echo text | xargs -0 -I {} git commit -n -m {}
sudo -u other git commit -n
env -i -u NAME git commit -n
time -p git commit -n
/usr/bin/timeout 60 bash -c "git commit -n"
EOF

while IFS= read -r command; do
  answer pass "${command}"
done << 'EOF'
git commit -m "a text"
git commit -m (Get-Date) -m "--no-verify"
git commit -m (echo --no-verify)
git commit -m "never use --no-verify"
git commit -m "--no-verify"
git commit -m '-n is --no-verify'
git commit -am "-n is --no-verify"
git commit --message "--no-verify"
git commit --trailer "-n: text" -m text
git merge -m "--no-verify" other
git commit -m 'git commit --no-verify is refused'
git commit -m text # not with --no-verify
git commit -mnote
git commit -F notes.txt
git commit --amend --no-edit
git commit -m text -- --no-verify
git push -n origin main
git merge -n other
git log -n 5
git status && echo --no-verify
grep -rn -- --no-verify docs
echo "git commit --no-verify"
git config core.hooksPath .githooks
git config core.hooksPath "$PWD/.githooks"
git config set core.hooksPath .githooks/
git config --get core.hooksPath
git config core.hooksPath
git config --unset user.name
git config --remove-section remote.other
ls -la
npm run commit -n
timeout 60 git commit -m "a text"
sudo -uroot git commit -m text
xargs -n 1 git commit -m
nice -n 10 git push
command -v git
timeout 60
export PATH; git commit -m text
EOF

answer deny $'git commit -m text \\\n  --no-verify'
answer deny $'git commit -m text `\n  --no-verify'
answer deny $'git add .\ngit commit -n'
answer deny $'git commit -F - <<\'EOF\' --no-verify\ntext\nEOF'
answer deny $'cat <<EOF > a.txt\ntext\nEOF\ngit commit --no-verify'
answer deny $'git commit -m "$(cat <<\'EOF\'\nthe "first\nsecond" line\nEOF\n)" --no-verify'
answer deny $'git commit -m @\'\nIt\'s "text"\n\'@ --no-verify'
answer pass $'cat > a.md <<\'EOF\'\ngit commit --no-verify\nEOF\ngit commit -m text'
answer pass $'cat <<-EOF\n\tgit commit --no-verify\n\tEOF\ngit commit -m text'
answer pass $'git commit -m @\'\nIt\'s a text\ngit commit --no-verify\n\'@'

# The text around the command does not count, and a call without a command passes
output="$(printf '{"tool_input":{"file_path":"a","content":"git commit --no-verify"}}' | bash "${hook}" 2>&1)"
status=$?
if ((status != 0)) || [[ -n "${output}" ]]; then
  printf 'FAIL: a call without a command gets an answer (%s, exit code %s)\n' "${output}" "${status}" >&2
  failures=$((failures + 1))
fi

# A hook that fails refuses the command with exit code 2, because the agent runs it after every other one.
# A Bash that is too old fails at shopt.
for program in awk shopt; do
  output="$(
    eval "${program}() { return 3; }"
    export -f "${program?}"
    call 'git commit --no-verify' | bash "${hook}" 2>&1
  )"
  status=$?
  if ((status != 2)) || [[ "${output}" != *'failed with exit code 3'* ]]; then
    printf 'FAIL: a hook whose %s fails does not refuse the command (%s, exit code %s)\n' "${program}" "${output}" "${status}" >&2
    failures=$((failures + 1))
  fi
done

# A long command is judged in time, because an agent runs it unchecked when the hook takes longer than its limit.
# The processor time counts and not the clock, because a busy computer stretches the clock without a fault in the hook.
TIMEFORMAT='%3U %3S'
long="$(printf 'echo "a line of a long script"\n%.0s' {1..3000})"
document="$(printf 'A line of a long text, which a here-document writes.\n%.0s' {1..5000})"
wait
for command in "${long}"$'\ngit commit --no-verify' $'cat > a.md <<\'EOF\'\n'"${document}"$'\nEOF\ngit commit --no-verify'; do
  used="$({ time judge deny "${command}" >> "${results}"; } 2>&1)"
  read -r user system <<< "${used}"
  # In milliseconds, because the decimal sign depends on the language
  milliseconds=$((10#${user//[!0-9]/} + 10#${system//[!0-9]/}))
  if ((milliseconds > 3000)); then
    printf 'FAIL: a command of %s characters takes %s ms of processor time, and 3000 is the most\n' "${#command}" "${milliseconds}" >&2
    failures=$((failures + 1))
  fi
done

cat "${results}" >&2
wrong="$(grep -c '^FAIL' "${results}")"
failures=$((failures + wrong))
if ((failures > 0)); then
  printf '%s failure(s).\n' "${failures}" >&2
  exit 1
fi
printf 'ok: refuse-check-bypass\n'
