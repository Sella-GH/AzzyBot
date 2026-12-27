#!/usr/bin/env bash
# Refuses a shell command of a coding agent that gets past the Git hooks: --no-verify, git commit -n, and another or no core.hooksPath.
# It reads the tool call as JSON from standard input and answers in the form of a PreToolUse hook of Claude Code (https://code.claude.com/docs/en/hooks).
# docs/500-operations/050-hooks.md#the-hook-of-a-coding-agent describes it. It stops a shortcut and no attack: a command that a script builds is not seen.
set -euo pipefail
shopt -s inherit_errexit

input="$(cat)"

# Nearly every command ends here, without another process
case "${input}" in
  *--no-veri* | *commit* | *[Hh][Oo][Oo][Kk][Ss][Pp][Aa][Tt][Hh]* | \
    *[Gg][Ii][Tt]_[Cc][Oo][Nn][Ff][Ii][Gg]* | *remove-section* | *git*am*) ;;
  *) exit 0 ;;
esac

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

# The line that starts at a position
function line_at(chars, at, size,    line) {
    for (; at <= size && chars[at] != "\n"; at++) line = line chars[at]
    return line
}

# Reads the command line that a word holds. The awk of macOS passes an array only when it is filled before the call.
function read_word(text,    chars, size) {
    size = split(text, chars, "")
    read_commands(chars, size)
}

# Reads one command, whose words are word[first..last] without their quotes, because Git gets them without the quotes too
function judge(word, first, last,    i, name, sub_command, lower, seen_key, removes, values) {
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
                if (values != "" && word[i] ~ ("^-[^-]*[" values "]$")) i++
            }
            # The time limit
            if (name == "timeout") i++
            continue
        }
        if (lower !~ /^(!|&|\.|if|then|else|elif|do|while|until|export|\{)$/) break
    }
    if (i > last) return

    if (name ~ /^(ba|z|da)?sh$|^pwsh$|^powershell$|^cmd$/) {
        for (i++; i < last; i++) if (tolower(word[i]) ~ /^(-[a-z]*c|-command|-commandwithargs|\/[ck])$/) { read_word(word[i + 1]); return }
        return
    }
    if (name ~ /^(eval|iex|invoke-expression)$/) { if (i < last) read_word(word[i + 1]); return }
    if (name != "git") return

    for (i++; i <= last && word[i] ~ /^-/; i++) {
        lower = tolower(word[i])
        if (word[i] == "-c" || lower == "--config-env") lower = tolower(word[++i])
        else if (word[i] == "-C" || lower ~ /^--(git-dir|work-tree|namespace|exec-path)$/) { i++; continue }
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

# Splits a command line into its commands and their words, in the common part of the syntax of a POSIX shell and PowerShell
function read_commands(chars, size,    at, c, next_c, word, count, open, current, mark, line, stop, waiting) {
    count = 0; open = 0; current = ""; waiting = ""
    for (at = 1; at <= size + 1; at++) {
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
                current = current c
            }
            continue
        }
        if (c == "\\" && next_c ~ /[ "\047;&|()]/) { current = current next_c; open = 1; at++; continue }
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

        if (open) word[++count] = current
        open = 0; current = ""
        if (c == " " || c == "\t") continue
        if (count) judge(word, 1, count)
        count = 0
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
}

{ json = json $0 "\n" }
END {
    if (match(json, /"command"[ \t\r\n]*:[ \t\r\n]*"/)) {
        start = RSTART + RLENGTH
        size = split(json, source, "")
        command[1] = ""
        size = read_json(source, start, size, command)
        read_commands(command, size)
    }
}
')"

if [[ -n "${reason}" ]]; then
  reason="$(printf '%s' "${reason}" | tr '\n\t' '  ' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')"
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"The command is refused, because %s. Fix what the check reports, or ask the owner (docs/000-handbook/010-working-rules.md#the-gate-and-the-push)."}}\n' \
    "${reason}"
fi
