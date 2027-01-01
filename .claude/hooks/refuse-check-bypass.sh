#!/usr/bin/env bash
# Refuses a shell command of a coding agent that gets past the Git hooks: --no-verify, git commit -n, and another or no core.hooksPath.
# It reads the tool call as JSON from standard input and answers in the form of a PreToolUse hook of Claude Code (https://code.claude.com/docs/en/hooks).
# docs/500-operations/050-hooks.md#the-hook-of-a-coding-agent describes it. It stops a shortcut and no attack: a command that a script builds is not seen.
set -euo pipefail

#######################################
# Refuses the command when the hook itself fails, because Claude Code runs a command after every exit code other than 2.
# Outputs:
#   The reason to standard error, which Claude Code gives to the agent
#######################################
refuse_after_failure() {
  local status=$?
  if ((status != 0)); then
    printf 'The command is refused, because %s failed with exit code %s and cannot tell whether the command gets past the Git hooks. Repair the hook, or ask the owner.\n' \
      '.claude/hooks/refuse-check-bypass.sh' "${status}" >&2
    exit 2
  fi
}

input="$(cat)"

# Nearly every command ends here, without another process
case "${input}" in
  *--no-veri* | *commit* | *[Hh][Oo][Oo][Kk][Ss][Pp][Aa][Tt][Hh]* | \
    *[Gg][Ii][Tt]_[Cc][Oo][Nn][Ff][Ii][Gg]* | *remove-section* | *git*am*) ;;
  *) exit 0 ;;
esac
trap refuse_after_failure EXIT
# Behind the trap, because a Bash that is too old fails here
shopt -s inherit_errexit

# Bytes are enough here, and awk reads a long command much faster without characters
reason="$(printf '%s' "${input}" | LC_ALL=C awk '
# Every text is read as an array of its characters, because substr() of some versions of awk measures the whole text at each call.

# Writes the characters of the JSON string that starts at a position into chars, and returns their number
function read_json(json, at, size, chars,    count, c) {
    for (; at <= size; at++) {
        c = json[at]
        if (c == "\"") break
        if (c == "\\") {
            c = json[++at]
            if (c == "n") c = "\n"
            else if (c == "t") c = "\t"
            else if (c == "r") continue
            else if (c == "u") {
                c = tolower(json[at + 1] json[at + 2] json[at + 3] json[at + 4])
                at += 4
                c = c == "0026" ? "&" : c == "0027" ? "\047" : c == "003c" ? "<" : c == "003e" ? ">" : "?"
            }
        }
        chars[++count] = c
    }
    return count + 0
}

function refuse(text) {
    print text
    exit
}

# The name of a program without its folder and .exe
function program(text) {
    text = tolower(text)
    sub(/^.*[\/\\]/, "", text)
    sub(/\.exe$/, "", text)
    return text
}

# The letters of the options that take the next word as their value, for a program that runs the command after its own options
function value_options(name) {
    if (name == "timeout") return "ks"
    if (name == "nice") return "n"
    if (name == "xargs") return "EILPadns"
    if (name == "sudo") return "CDRTUghprtu"
    if (name == "env") return "Cu"
    if (name == "stdbuf") return "eio"
    if (name == "exec") return "a"
    if (name == "time") return "fo"
    return ""
}

# The long options of the same programs, which take the next word as their value when they have no = in them
function long_value_options(name) {
    if (name == "timeout") return " --kill-after --signal"
    if (name == "nice") return " --adjustment"
    if (name == "xargs") return " --arg-file --delimiter --max-args --max-chars --max-procs --process-slot-var"
    if (name == "sudo") return " --chdir --chroot --close-from --command-timeout --group --host --other-user --prompt --role --type --user"
    if (name == "env") return " --chdir --unset"
    if (name == "stdbuf") return " --error --input --output"
    if (name == "time") return " --format --output"
    return ""
}

# The line that starts at a position
function line_at(chars, at, size,    line) {
    for (; at <= size && chars[at] != "\n"; at++) line = line chars[at]
    return line
}

# Reads the command line that a word holds. The awk of macOS passes an array only when it is filled before the call.
function read_word(text,    chars, size) {
    size = split(text, chars, "")
    read_commands(chars, 1, size, "")
}

# The position of the program that a command starts, behind the variables, the keywords and the programs that run another one. Without a program it is last + 1.
function program_position(word, first, last,    i, name, lower, values) {
    for (i = first; i <= last; i++) {
        lower = tolower(word[i])
        if (lower ~ /^([a-z_][a-z0-9_]*=|\$env:git_config)/) {
            if (lower ~ /^(\$env:)?git_config/) refuse("it changes the configuration of Git through the environment")
            continue
        }
        name = program(word[i])
        if (name ~ /^(command|env|exec|nice|nohup|setsid|stdbuf|sudo|time|timeout|xargs)$/) {
            values = value_options(name)
            while (i < last && word[i + 1] ~ /^-/) {
                i++
                # The first letter with a value takes the rest of its word as the value, so the next word is one only behind the last letter
                if (values != "" && word[i] ~ ("^-[^-" values "]*[" values "]$")) i++
                # Such a program also takes the start of the name of a long option
                else if (word[i] ~ /^--[a-z]/ && index(long_value_options(name), " " word[i])) i++
            }
            # The time limit
            if (name == "timeout") i++
            continue
        }
        if (lower !~ /^(!|&|\.|if|then|else|elif|do|while|until|export|\{)$/) break
    }
    return i
}

# Whether a bracket behind the words of a command holds an argument, as in PowerShell. That counts only for a program whose arguments are judged.
# Every other bracket starts a command of its own, such as a subshell, a condition, a pattern of a case or the definition of a function.
function takes_bracket(word, last, chars, at, size,    i) {
    i = program_position(word, 1, last)
    if (i > last || program(word[i]) !~ /^(git|(ba|z|da)?sh|pwsh|powershell|cmd|eval|iex|invoke-expression)$/) return 0
    if (i < last) return 1
    for (at++; at <= size && chars[at] ~ /[ \t]/; at++);
    return chars[at] != ")"
}

# Reads one command, whose words are word[first..last] without their quotes, because Git gets them without the quotes too
function judge(word, first, last,    i, name, sub_command, lower, seen_key, removes) {
    i = program_position(word, first, last)
    if (i > last) return
    name = program(word[i])

    if (name ~ /^(ba|z|da)?sh$|^pwsh$|^powershell$|^cmd$/) {
        for (i++; i < last; i++) if (tolower(word[i]) ~ /^(-[a-z]*c|-command|-commandwithargs|\/[ck])$/) { read_word(word[i + 1]); return }
        return
    }
    if (name ~ /^(eval|iex|invoke-expression)$/) { if (i < last) read_word(word[i + 1]); return }
    if (name != "git") return

    for (i++; i <= last && word[i] ~ /^-/; i++) {
        lower = tolower(word[i])
        if (word[i] == "-c" || lower == "--config-env") lower = tolower(word[++i])
        else if (word[i] == "-C" || lower ~ /^--(git-dir|work-tree|namespace|exec-path|attr-source)$/) { i++; continue }
        if (lower ~ /^(--config-env=)?core\.hookspath/) refuse("it replaces core.hooksPath for one command")
    }
    if (i > last) return
    sub_command = word[i]

    if (sub_command == "config") {
        for (i++; i <= last; i++) {
            lower = tolower(word[i])
            if (lower ~ /^(--)?unset(-all)?$/ || lower ~ /^(--)?(remove|rename)-section$/) { removes = lower ~ /section/ ? "section" : "key"; continue }
            if (removes == "section" && lower == "core") refuse("it removes the section with core.hooksPath")
            if (lower == "core.hookspath") {
                if (removes == "key") refuse("it removes core.hooksPath")
                seen_key = 1
                continue
            }
            if (seen_key && lower !~ /^-/) {
                if (word[i] !~ /(^|[\/\\])\.githooks[\/\\]?$/) refuse("it points core.hooksPath away from .githooks")
                return
            }
        }
        return
    }

    if (sub_command !~ /^(commit|merge|push|rebase|am|pull|cherry-pick|revert)$/) return
    for (i++; i <= last && word[i] != "--"; i++) {
        # The value of an option is a text, such as a message that names an option
        if (word[i] ~ /^--(file|message|trailer)$/) { i++; continue }
        if (sub_command == "commit" && word[i] ~ /^-[abeiopqsvz]*[CFcmt]$/) { i++; continue }
        if (sub_command == "merge" && word[i] ~ /^-[enqv]*[FXms]$/) { i++; continue }
        if (word[i] ~ /^--no-verif?y?$/) refuse("git " sub_command " " word[i] " skips the Git hooks")
        # The letters after an option with a value belong to the value
        if (sub_command == "commit" && word[i] ~ /^-[abeiopqsvz]*n/) refuse("git commit " word[i] " skips the Git hooks (-n is --no-verify)")
        if (sub_command == "am" && word[i] == "-n") refuse("git am -n skips the Git hooks")
    }
}

# Returns 1 for a command that opens a case, -1 for the one that closes it, and 0 for every other
function case_change(word, count,    i) {
    for (i = 1; i < count && word[i] ~ /^(!|if|then|else|elif|do|while|until|time|\{)$/; i++);
    if (word[i] == "case") return 1
    return word[i] == "esac" ? -1 : 0
}

# Splits a command line into its commands and their words, in the common part of the syntax of a POSIX shell and PowerShell.
# A command substitution and an argument in brackets are a command line of their own, which ends at the character in end, and $() stands for it in the word around it.
# Returns the position where it ended.
function read_commands(chars, at, size, end,    c, next_c, word, count, open, current, mark, line, stop, waiting, depth, cases) {
    count = 0; open = 0; current = ""; waiting = ""; depth = 0; cases[0] = 0
    for (; at <= size + 1; at++) {
        c = at > size ? "\n" : chars[at]
        next_c = chars[at + 1]

        # A line that goes on
        if ((c == "\\" || c == "`") && next_c == "\n") { at++; c = " " }

        # A here-string of PowerShell
        if (c == "@" && !open && (next_c == "\047" || next_c == "\"") && chars[at + 2] == "\n") {
            for (at += 2; at < size && !(chars[at] == "\n" && chars[at + 1] == next_c && chars[at + 2] == "@"); at++);
            at += 2
            open = 1
            continue
        }
        if (c == "\047" || c == "\"") {
            mark = c
            open = 1
            for (at++; at <= size; at++) {
                c = chars[at]
                if (c == mark) break
                if (c == "\\" && mark == "\"" && chars[at + 1] ~ /["\\$`]/) c = chars[++at]
                else if (c == "$" && mark == "\"" && chars[at + 1] == "(") {
                    at = read_commands(chars, at + 2, size, ")")
                    c = "$()"
                }
                current = current c
            }
            continue
        }
        if (c == "\\" && next_c ~ /[ "\047;&|()]/) { current = current next_c; open = 1; at++; continue }
        if ((c == "$" && next_c == "(") || (c == "`" && end != "`" && index(line_at(chars, at + 1, size), "`"))) {
            at = read_commands(chars, at + (c == "$" ? 2 : 1), size, c == "$" ? ")" : "`")
            current = current "$()"
            open = 1
            continue
        }
        if (c == "#" && !open) {
            while (at < size && chars[at + 1] != "\n") at++
            continue
        }
        # The text of a here-document starts in the next line
        if (c == "<" && next_c == "<" && chars[at + 2] != "<") {
            line = line_at(chars, at + 2, size)
            stop = at + 1 + length(line)
            sub(/^-?[ \t]*/, "", line)
            if (match(line, /^["\047\\]?[A-Za-z0-9_]+["\047]?/)) {
                at = stop - length(line) + RLENGTH
                waiting = substr(line, 1, RLENGTH)
                gsub(/["\047\\]/, "", waiting)
                continue
            }
        }
        if (c !~ /[ \t\n;&|()`]/) { current = current c; open = 1; continue }
        if (c == "(" && count + open) {
            if (open) word[count + 1] = current
            if (takes_bracket(word, count + open, chars, at, size)) {
                at = read_commands(chars, at + 1, size, ")")
                current = current "$()"
                open = 1
                continue
            }
        }

        if (open) word[++count] = current
        open = 0; current = ""
        if (c == " " || c == "\t") continue
        if (count) {
            judge(word, 1, count)
            cases[depth] += case_change(word, count)
        }
        count = 0
        # The brackets of a subshell or an expression inside the substitution. In an open case, a closing one ends a pattern.
        if (c == "(") cases[++depth] = 0
        else if (c != ")" || cases[depth] <= 0) {
            if (c == end && !depth) return at
            if (c == ")" && depth) depth--
        }
        if (c == "\n" && waiting != "") {
            for (at++; at <= size; at += length(line) + 1) {
                line = line_at(chars, at, size)
                stop = line
                sub(/^\t+/, "", stop)
                if (stop == waiting) { at += length(line); break }
            }
            waiting = ""
        }
    }
    return size
}

{ json = json $0 "\n" }
END {
    if (match(json, /"command"[ \t\r\n]*:[ \t\r\n]*"/)) {
        start = RSTART + RLENGTH
        size = split(json, source, "")
        command[1] = ""
        size = read_json(source, start, size, command)
        read_commands(command, 1, size, "")
    }
}
')"

if [[ -n "${reason}" ]]; then
  reason="$(printf '%s' "${reason}" | tr '\n\t' '  ' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')"
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"The command is refused, because %s. Fix what the check reports, or ask the owner (docs/000-handbook/010-working-rules.md#the-gate-and-the-push)."}}\n' \
    "${reason}"
fi
