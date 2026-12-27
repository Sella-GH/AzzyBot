BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'CheckConfiguration'

    function script:Read-Configuration
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Json)

        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path (Join-Path $root 'scripts') -Force
        if ($Json)
        {
            [System.IO.File]::WriteAllText((Join-Path $root 'scripts/checks.json'), $Json)
        }

        return Get-CheckConfiguration -Root $root
    }
}

Describe 'Get-CheckConfiguration' {
    It 'returns the defaults without the file' {
        $configuration = Read-Configuration ''

        $configuration.Documentation.Exclude | Should-BeCollection @()
        $configuration.Documentation.Unnumbered | Should-BeCollection @()
        $configuration.Documentation.Folders | Should-BeCollection @()
        $configuration.Documentation.Neighbours | Should-BeCollection @()
        $configuration.Documentation.Commit | Should-BeFalse
        $configuration.Conventions.Rules | Should-BeCollection @()
        $configuration.Conventions.Exempt.Count | Should-Be 0
        $configuration.Conventions.Diagnostics | Should-BeCollection @()
        $configuration.Conventions.Names | Should-BeCollection @()
        $configuration.FrameworkFirst.Code |
            Should-BeCollection @('src/**', 'tests/**', 'tools/**', 'samples/**', 'scripts/**', 'Directory.*.props', 'Directory.*.targets')
        $configuration.PullRequest.Exempt.Count | Should-Be 0
        $configuration.Spelling.Exclude | Should-BeCollection @()
        $configuration.Spelling.Allow.Count | Should-Be 0
        $configuration.Shell.Exclude | Should-BeCollection @()
        $configuration.WorkflowPins.Advisories | Should-BeCollection @()
    }

    It 'reads every key' {
        $configuration = Read-Configuration @'
{
    "documentation": { "exclude": ["docs/old/**"], "unnumbered": ["docs/site/**"], "folders": ["guides", "server/guides"], "neighbours": ["example/shop-api"], "commit": true },
    "conventions": { "rules": ["xml-remarks"], "exempt": { "*": ["data/**"], "dash": ["a.md", "b.md"] }, "diagnostics": ["src/Analyzers/**"], "names": ["Visual Studio"] },
    "frameworkFirst": { "code": ["app/**"] },
    "pullRequest": { "exempt": { "$comment": "why", "*": ["sync[bot]"], "framework-first-check": ["release[bot]"] } },
    "spelling": { "exclude": ["vendor/**"], "allow": [{ "$comment": "why", "path": ["a/**"], "words": ["color"], "reason": "A name" }] },
    "shell": { "exclude": [".githooks/post-*"] },
    "workflowPins": { "advisories": [{ "$comment": "why", "address": "https://github.com/advisories/GHSA-aaaa-bbbb-cccc", "reason": "No fix", "date": "2026-12-25" }] }
}
'@

        $configuration.Documentation.Exclude | Should-BeCollection @('docs/old/**')
        $configuration.Documentation.Unnumbered | Should-BeCollection @('docs/site/**')
        $configuration.Documentation.Folders | Should-BeCollection @('guides', 'server/guides')
        $configuration.Documentation.Neighbours | Should-BeCollection @('example/shop-api')
        $configuration.Documentation.Commit | Should-BeTrue
        $configuration.Conventions.Rules | Should-BeCollection @('xml-remarks')
        $configuration.Conventions.Exempt['*'] | Should-BeCollection @('data/**')
        $configuration.Conventions.Exempt['dash'] | Should-BeCollection @('a.md', 'b.md')
        $configuration.Conventions.Diagnostics | Should-BeCollection @('src/Analyzers/**')
        $configuration.Conventions.Names | Should-BeCollection @('Visual Studio')
        $advisory = $configuration.WorkflowPins.Advisories[0]
        $advisory.Address | Should-BeString 'https://github.com/advisories/GHSA-aaaa-bbbb-cccc'
        $advisory.Reason | Should-BeString 'No fix'
        $advisory.Date | Should-BeString '2026-12-25'
        $configuration.FrameworkFirst.Code | Should-BeCollection @('app/**')
        @($configuration.PullRequest.Exempt.Keys) | Should-BeCollection @('*', 'framework-first-check')
        $configuration.PullRequest.Exempt['*'] | Should-BeCollection @('sync[bot]')
        $configuration.PullRequest.Exempt['framework-first-check'] | Should-BeCollection @('release[bot]')
        $configuration.Spelling.Exclude | Should-BeCollection @('vendor/**')
        $configuration.Spelling.Allow[0].Path | Should-BeCollection @('a/**')
        $configuration.Spelling.Allow[0].Words | Should-BeCollection @('color')
        $configuration.Spelling.Allow[0].Reason | Should-Be 'A name'
        $configuration.Shell.Exclude | Should-BeCollection @('.githooks/post-*')
    }

    It 'takes a key that starts with a dollar sign as a comment' {
        $configuration = Read-Configuration '{ "$comment": "text", "documentation": { "$comment": "text", "commit": true } }'

        $configuration.Documentation.Commit | Should-BeTrue
    }

    It 'refuses the further folder <Folder>' -ForEach @(
        @{ Folder = 'docs' }, @{ Folder = 'docs/guides' }, @{ Folder = 'guides/' }, @{ Folder = '/guides' }, @{ Folder = '.' }
        @{ Folder = '../guides' }, @{ Folder = 'a/../guides' }, @{ Folder = 'guides/**' }, @{ Folder = 'a//b' }, @{ Folder = 'C:guides' }
    ) {
        { Read-Configuration "{ `"documentation`": { `"folders`": [`"$Folder`"] } }" } |
            Should-Throw -ExceptionType ([System.IO.InvalidDataException]) -ExceptionMessage '*in documentation.folders*'
    }

    It 'takes a further folder whose name starts like docs or with a dot' {
        (Read-Configuration '{ "documentation": { "folders": ["docs-old", ".guides"] } }').Documentation.Folders |
            Should-BeCollection @('docs-old', '.guides')
    }

    It 'refuses the neighbour <Neighbour>' -ForEach @(
        @{ Neighbour = 'shop-api' }, @{ Neighbour = 'example/..' }, @{ Neighbour = 'example/shop/api' }
        @{ Neighbour = 'https://github.com/example/shop-api' }
    ) {
        { Read-Configuration "{ `"documentation`": { `"neighbours`": [`"$Neighbour`"] } }" } |
            Should-Throw -ExceptionType ([System.IO.InvalidDataException]) -ExceptionMessage '*repository as owner/name*'
    }

    It 'refuses two neighbours of one name, because both would lie in the same folder' {
        { Read-Configuration '{ "documentation": { "neighbours": ["example/shop-api", "other/Shop-Api"] } }' } |
            Should-Throw -ExceptionType ([System.IO.InvalidDataException]) -ExceptionMessage '*two repositories Shop-Api*'
    }

    It 'takes such a key of the exemptions for a comment, not for a rule' {
        $configuration = Read-Configuration '{ "conventions": { "exempt": { "$comment": "why", "dash": ["a.md"] } } }'
        $exempt = $configuration.Conventions.Exempt

        @($exempt.Keys) | Should-BeCollection @('dash')
    }

    It 'reads an empty list of exemptions as an empty list' {
        $exempt = (Read-Configuration '{ "conventions": { "exempt": { "*": [] } } }').Conventions.Exempt

        Should-HaveType -Actual $exempt['*'] -Expected ([string[]])
        $exempt['*'].Count | Should-Be 0
    }

    It 'reads the file of a relative root against the location of PowerShell' {
        Set-RepositoryFile (Join-Path $TestDrive 'relative.v1') 'scripts/checks.json' '{ "documentation": { "commit": true } }'
        Push-Location -LiteralPath $TestDrive
        try
        {
            (Get-CheckConfiguration -Root 'relative.v1').Documentation.Commit | Should-BeTrue
        }
        finally
        {
            Pop-Location
        }
    }

    It 'keeps the error of the reader as the inner exception' {
        $caught = $null
        try { Read-Configuration '{' } catch { $caught = $_.Exception }
        $caught.InnerException | Should-NotBeNull -ErrorAction Stop
        $caught.Message | Should-BeLikeString "*$([System.Management.Automation.WildcardPattern]::Escape($caught.InnerException.Message))"
    }

    It 'refuses <Name>' -ForEach @(
        @{ Name = 'text that is no JSON'; Json = '{'; Message = '*is not valid JSON*' }
        @{ Name = 'a list as the root'; Json = '[]'; Message = '*must hold a JSON object*' }
        @{ Name = 'an unknown section'; Json = '{ "docs": {} }'; Message = '*unknown key docs*' }
        @{ Name = 'a section in another letter case'; Json = '{ "Documentation": {} }'; Message = '*unknown key Documentation*' }
        @{ Name = 'an unknown key'; Json = '{ "documentation": { "skip": [] } }'; Message = '*unknown key documentation.skip*' }
        @{
            Name = 'a key with an invisible character before its $'
            Json = "{ `"$([char]0x200B)`$comment`": 1 }"
            Message = '*unknown key*'
        }
        @{ Name = 'a section that is no object'; Json = '{ "documentation": [] }'; Message = '*an object in documentation*' }
        @{ Name = 'a string instead of true'; Json = '{ "documentation": { "commit": "true" } }'; Message = '*true or false in documentation.commit*' }
        @{ Name = 'a string instead of a list'; Json = '{ "documentation": { "exclude": "docs/**" } }'; Message = '*documentation.exclude*' }
        @{ Name = 'an empty glob'; Json = '{ "frameworkFirst": { "code": [""] } }'; Message = '*frameworkFirst.code*' }
        @{ Name = 'a shell glob that is no list'; Json = '{ "shell": { "exclude": "a.sh" } }'; Message = '*shell.exclude*' }
        @{ Name = 'exemptions that are no object'; Json = '{ "conventions": { "exempt": [] } }'; Message = '*conventions.exempt*' }
        @{ Name = 'exempt bots that are no object'; Json = '{ "pullRequest": { "exempt": ["sync[bot]"] } }'; Message = '*pullRequest.exempt*' }
        @{ Name = 'an unknown check'; Json = '{ "pullRequest": { "exempt": { "title": ["sync[bot]"] } } }'; Message = '*unknown check title*' }
        @{
            Name = 'a person among the exempt bots'
            Json = '{ "pullRequest": { "exempt": { "*": ["sync[bot]", "example-owner"] } } }'
            Message = '*exempts example-owner in pullRequest.exempt.**'
        }
        @{ Name = 'advisories that are no list'; Json = '{ "workflowPins": { "advisories": {} } }'; Message = '*list of objects in workflowPins.advisories*' }
        @{ Name = 'an advisory that is no object'; Json = '{ "workflowPins": { "advisories": ["a"] } }'; Message = '*list of objects in workflowPins.advisories*' }
        @{ Name = 'an unknown key of an advisory'; Json = '{ "workflowPins": { "advisories": [{ "url": "a" }] } }'; Message = '*unknown key workflowPins.advisories.url*' }
        @{
            Name = 'an advisory without a date'
            Json = '{ "workflowPins": { "advisories": [{ "address": "https://github.com/advisories/GHSA-aaaa-bbbb-cccc", "reason": "b" }] } }'
            Message = '*needs address*'
        }
        @{
            Name = 'an advisory at another address'
            Json = '{ "workflowPins": { "advisories": [{ "address": "GHSA-aaaa-bbbb-cccc", "reason": "b", "date": "2026-12-25" }] } }'
            Message = '*needs address*'
        }
        @{ Name = 'allowances that are no list'; Json = '{ "spelling": { "allow": {} } }'; Message = '*list of objects in spelling.allow*' }
        @{ Name = 'an allowance that is no object'; Json = '{ "spelling": { "allow": ["color"] } }'; Message = '*list of objects in spelling.allow*' }
        @{ Name = 'an unknown key of an allowance'; Json = '{ "spelling": { "allow": [{ "paths": [] }] } }'; Message = '*unknown key spelling.allow.paths*' }
        @{
            Name = 'an allowance without a reason'
            Json = '{ "spelling": { "allow": [{ "path": ["a"], "words": ["b"] }] } }'
            Message = '*needs a reason*'
        }
        @{
            Name = 'a reason that is no text'
            Json = '{ "spelling": { "allow": [{ "path": ["a"], "words": ["b"], "reason": 1 }] } }'
            Message = '*needs a reason*'
        }
        @{
            Name = 'an allowance without words'
            Json = '{ "spelling": { "allow": [{ "path": ["a"], "reason": "r" }] } }'
            Message = '*path and in words*'
        }
        @{
            Name = 'a path that is no list'
            Json = '{ "spelling": { "allow": [{ "path": "a", "words": ["b"], "reason": "r" }] } }'
            Message = '*spelling.allow.path*'
        }
    ) {
        { Read-Configuration $Json } |
            Should-Throw -ExceptionType ([System.IO.InvalidDataException]) -ExceptionMessage $Message
    }
}
