#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeDiscovery {
    # The trailers of each tool that the check knows
    $script:Trailer = @(
        @{
            Tool = 'Claude'
            Value = @(
                'Claude <noreply@anthropic.com>', 'Claude Opus 4.5 <noreply@anthropic.com>',
                'Claude Sonnet 5.5 <noreply@anthropic.com>', 'Claude Code <noreply@anthropic.com>', 'Claude'
            )
        }
        @{
            Tool = 'GitHub Copilot'
            Value = @(
                'Copilot <175728472+Copilot@users.noreply.github.com>',
                'copilot-swe-agent[bot] <198982749+Copilot@users.noreply.github.com>',
                'GitHub Copilot <noreply@github.com>'
            )
        }
        @{ Tool = 'OpenAI Codex'; Value = @('Codex <codex@openai.com>', 'OpenAI Codex <noreply@openai.com>') }
        @{ Tool = 'ChatGPT'; Value = @('ChatGPT <noreply@chatgpt.com>', 'ChatGPT-4o <bot@example.org>') }
        @{ Tool = 'Cursor'; Value = @('Cursor Agent <cursoragent@cursor.com>', 'Cursor <noreply@cursor.com>') }
        @{ Tool = 'Gemini'; Value = @('Gemini <noreply@google.com>', 'gemini-code-assist[bot] <176961590+gemini-code-assist[bot]@users.noreply.github.com>') }
        @{ Tool = 'Aider'; Value = @('aider (gpt-4o) <noreply@aider.chat>') }
        @{ Tool = 'Devin'; Value = @('Devin AI <158243242+devin-ai-integration[bot]@users.noreply.github.com>', 'Devin <noreply@example.org>') }
        @{ Tool = 'Windsurf'; Value = @('Windsurf <noreply@windsurf.com>') }
        @{ Tool = 'Jules'; Value = @('google-labs-jules[bot] <161369871+google-labs-jules[bot]@users.noreply.github.com>') }
    )
}

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'AttributionCheck'
    $script:Script = Join-Path $script:Scripts 'Test-Attribution.ps1'

    function script:Get-Tool
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Text, [string]$Kind = 'commit')

        return Find-Attribution -Text $Text -Kind $Kind | ForEach-Object Tool
    }

    # A repository with a base commit and a branch of one commit with the message, and the base
    function script:New-AttributionRepository
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Message)

        $repository = New-Repository 'attribution'
        $base = git -C $repository rev-parse HEAD
        Add-RepositoryCommit $repository @('b.txt') $Message
        return [pscustomobject]@{ Path = $repository; Base = $base }
    }

    # The check on the command line in the repository, with the variables of the pull request empty unless given
    function script:Invoke-Cli
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Repository, [string[]]$Argument, [hashtable]$Environment = @{})

        $variables = @{ PR_TITLE = ''; PR_BODY = ''; PR_AUTHOR = '' }
        foreach ($key in $Environment.Keys)
        {
            $variables[$key] = $Environment[$key]
        }
        Push-Location $Repository
        try
        {
            return Invoke-AttributionCheck -ArgumentList $Argument -Environment $variables
        }
        finally
        {
            Pop-Location
        }
    }
}

Describe 'Find-Attribution' {
    It 'finds every AI trailer variant of <Tool>' -ForEach $script:Trailer {
        foreach ($value in $Value)
        {
            Get-Tool "Fix it`n`nCo-Authored-By: $value" | Should-BeCollection @($Tool) -Because $value
        }
    }

    It 'has a trailer test for every tool' -ForEach @(@{ Tested = @($script:Trailer | ForEach-Object { $_.Tool }) }) {
        @(Get-AttributionTool | Sort-Object) | Should-BeCollection @($Tested | Sort-Object)
    }

    It 'matches the trailer key <Key> in any letter case and with spaces around the colon' -ForEach @(
        @{ Key = 'Co-Authored-By: ' }
        @{ Key = 'Co-authored-by: ' }
        @{ Key = 'co-authored-by: ' }
        @{ Key = 'CO-AUTHORED-BY: ' }
        @{ Key = 'Co-Authored-By : ' }
        @{ Key = 'Co-authored-by:' }
        @{ Key = '  Co-Authored-By: ' }
    ) {
        @(Find-Attribution -Text "${Key}Claude <noreply@anthropic.com>" -Kind commit).Count | Should-Be 1
    }

    It 'names the line, the rule and the tool' {
        $findings = @(
            Find-Attribution -Text "Subject`n`nBody`n`nCo-Authored-By: Claude <noreply@anthropic.com>`n" -Kind commit
        )
        $findings.Count | Should-Be 1
        $findings[0].Line | Should-Be 5
        $findings[0].Rule | Should-BeString 'trailer'
        $findings[0].Tool | Should-BeString 'Claude'
        $findings[0].Text | Should-BeString 'Co-Authored-By: Claude <noreply@anthropic.com>' -CaseSensitive
    }

    It 'finds the trailer with the link of a session' {
        $found = @(Find-Attribution -Text "Change a file`n`nClaude-Session: https://example.com/1" -Kind commit)
        $found.Count | Should-Be 1
        $found[0].Rule | Should-BeString 'session'
        $found[0].Line | Should-Be 3
        (Find-AttributionProblem -Commits @([pscustomobject]@{ Sha = 'a' * 40; Message = 'claude-session: x' })).Message |
            Should-BeLikeString 'a line links the session of an AI tool (Claude)*'
    }

    It 'finds the generated line of Claude Code in a commit, the title and the text' {
        $line = "$([char]::ConvertFromUtf32(0x1F916)) Generated with [Claude Code](https://claude.com/claude-code)"
        $findings = @(Find-Attribution -Text $line -Kind commit)
        $findings.Count | Should-Be 1
        $findings[0].Line | Should-Be 1
        $findings[0].Rule | Should-BeString 'generated'
        $findings[0].Tool | Should-BeString 'Claude'
        $findings[0].Text | Should-BeString $line -CaseSensitive
        @(Find-Attribution -Text $line -Kind text).Count | Should-Be 1
        @(Find-Attribution -Text $line -Kind title).Count | Should-Be 1
        @(Find-Attribution -Text 'Generated by Claude Code' -Kind text).Count | Should-Be 1 -Because 'no footer is accepted'
        @(Find-Attribution -Text '*Generated with Claude Opus 4.5*' -Kind commit).Count | Should-Be 1
    }

    It 'finds the generated line <Line>' -ForEach @(
        @{ Line = 'Generated with GitHub Copilot' }
        @{ Line = 'Generated by Copilot' }
        @{ Line = 'Generated with OpenAI Codex' }
        @{ Line = 'Generated by ChatGPT' }
        @{ Line = 'Generated with [Cursor](https://cursor.com)' }
        @{ Line = 'Generated by Gemini CLI' }
        @{ Line = 'Generated with aider' }
        @{ Line = 'Generated by Devin' }
        @{ Line = '> Generated by Windsurf' }
    ) {
        @(Find-Attribution -Text $Line -Kind commit).Count | Should-Be 1
    }

    It 'finds nothing in the trailer of <Person>' -ForEach @(
        @{ Person = 'Jane Doe <jane@example.org>' }
        @{ Person = '1234567+example-owner@users.noreply.github.com' }
        @{ Person = 'Claude Dupont <claude.dupont@example.org>' }
        @{ Person = 'Devin Smith <devin@example.org>' }
        @{ Person = 'dependabot[bot] <49699333+dependabot[bot]@users.noreply.github.com>' }
    ) {
        Find-Attribution -Text "Co-authored-by: $Person" -Kind commit | Should-BeCollection @()
    }

    It 'finds nothing in prose that only mentions a tool: <Line>' -ForEach @(
        @{ Line = 'Generated with care' }
        @{ Line = 'The code was generated by the model generator' }
        @{ Line = 'Run Claude Code to see it' }
        @{ Line = 'Generated with Claude Code and more words' }
    ) {
        Find-Attribution -Text $Line -Kind commit | Should-BeCollection @()
    }

    It 'reads fenced code in the text as a quote and in a commit as an attribution' {
        $text = (@('Rule:', '', '```', 'Co-Authored-By: Claude <noreply@anthropic.com>', '```', '') -join "`n")
        Find-Attribution -Text $text -Kind text | Should-BeCollection @()
        @(Find-Attribution -Text $text -Kind commit).Count | Should-Be 1
    }
}

Describe 'Invoke-AttributionCheck' {
    It 'passes a clean pull request' {
        $repository = New-AttributionRepository 'Add b'
        (Invoke-Cli $repository.Path @('--base', $repository.Base) @{ PR_TITLE = 'Add b'; PR_BODY = 'Text' }).ExitCode |
            Should-Be 0
    }

    It 'refuses an attribution in a commit and in the title' {
        $repository = New-AttributionRepository "Add b`n`nCo-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>"
        $commit = Invoke-Cli $repository.Path @('--base', $repository.Base)
        $commit.ExitCode | Should-Be 1
        $commit.Output -join "`n" | Should-MatchString 'commit [0-9a-f]{7}, line 3'
        $title = Invoke-Cli $repository.Path @('--base', $repository.Base, '--title', 'Generated with Claude Code')
        $title.Output -join "`n" | Should-MatchString 'pull request title'
    }

    It 'refuses an attribution in the text' {
        $repository = New-AttributionRepository 'Add b'
        $text = Invoke-Cli $repository.Path @('--base', $repository.Base) @{ PR_BODY = "Text`n`nGenerated with [Claude Code](https://claude.com/claude-code)" }
        $text.ExitCode | Should-Be 1
        $text.Output -join "`n" | Should-MatchString 'pull request text, line 3'
    }

    It 'finds the attribution behind the control character <Code> in a commit message' -ForEach @(
        @{ Code = 0x1e }
        @{ Code = 0x1f }
    ) {
        $repository = New-AttributionRepository "Add b`n`n$([char]$Code)`nCo-Authored-By: Claude <noreply@anthropic.com>"
        $result = Invoke-Cli $repository.Path @('--base', $repository.Base)
        $result.ExitCode | Should-Be 1
        $result.Output[-1] | Should-BeString 'attribution-check: 1 finding(s).' -CaseSensitive
    }

    It 'does not check a pull request of dependabot[bot]' {
        $repository = New-AttributionRepository "Bump`n`nCo-Authored-By: Claude <noreply@anthropic.com>"
        (Invoke-Cli $repository.Path @('--base', $repository.Base, '--author', 'dependabot[bot]')).ExitCode |
            Should-Be 0
        (Invoke-Cli $repository.Path @('--base', $repository.Base, '--author', 'example-owner')).ExitCode | Should-Be 1
    }

    It 'exits with 2 when the tool fails' {
        $repository = New-AttributionRepository 'Add b'
        (Invoke-Cli $repository.Path @('--base', 'does-not-exist')).ExitCode | Should-Be 2
        (Invoke-Cli $repository.Path @('--unknown')).ExitCode | Should-Be 2
    }
}

Describe 'Test-Attribution.ps1' {
    It 'prints the findings and exits with 1 for an attribution in a commit' {
        $repository = New-AttributionRepository "Add b`n`nCo-Authored-By: Claude <noreply@anthropic.com>"
        $run = Invoke-ChildScript $script:Script @(
            '--base', $repository.Base, '--title', 'Add b', '--body', 'Text', '--author', 'example-owner'
        ) $repository.Path
        $run.ExitCode | Should-Be 1
        $run.Line[-1] | Should-BeString 'attribution-check: 1 finding(s).' -CaseSensitive
    }

    It 'fails for a text that keeps a pattern busy for longer than the limit' {
        $repository = New-AttributionRepository 'Add b'
        $body = Join-Path $TestDrive 'long.md'
        # The pattern that trims a line takes quadratic time on a long run of punctuation inside it, many times the limit, and finds nothing in the end
        [System.IO.File]::WriteAllText($body, "a$('!' * 200000)a`n")
        $run = Invoke-ChildScript $script:Script @(
            '--base', $repository.Base, '--title', 'Add b', '--body-file', $body, '--author', 'example-owner'
        ) $repository.Path
        $run.ExitCode | Should-Be 2
        $run.Line -join "`n" | Should-MatchString '(?m)^attribution-check: failed: '
    }
}
