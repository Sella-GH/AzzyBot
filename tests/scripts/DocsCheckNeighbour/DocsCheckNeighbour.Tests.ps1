#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../DocsCheckTestHelpers.ps1')
    Import-ScriptModule 'DocsCheckMarkdown', 'DocsCheckNeighbour'

    # A folder with the repository own, which has the origin example/own, and beside it the neighbour shop-api
    $script:Family = Join-Path $TestDrive 'family'
    $script:Own = Join-Path $script:Family 'own'
    $script:Neighbour = Join-Path $script:Family 'shop-api'
    Set-DocsRepositoryFile $script:Own 'docs/here.md' "# Here`n"
    Set-DocsRepositoryFile $script:Neighbour 'docs/guide.md' "# Guide`n`n## Real heading`n"
    Set-DocsRepositoryFile $script:Neighbour '.github/workflows/check.yml' 'name: Check'
    git init --quiet $script:Own
    git -C $script:Own remote add origin https://github.com/example/own.git

    function script:Get-NeighbourResult
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Text, [string]$Path = 'docs/page.md', [string[]]$Name = @('example/shop-api', 'example/shop-web'))

        $neighbour = @(Resolve-DocsCheckNeighbour -Root $script:Own -Names $Name)
        $document = ConvertTo-DocsCheckDocument -Path $Path -Text $Text

        return Get-DocsCheckNeighbourResult -Documents @($document) -Root $script:Own -Repositories $neighbour
    }
}

Describe 'Resolve-DocsCheckNeighbour' {
    It 'gives the repository itself its own folder and each neighbour the one beside it' {
        $found = @(Resolve-DocsCheckNeighbour -Root $script:Own -Names 'example/shop-api', 'example/shop-web')

        $found.FullName | Should-BeCollection @('example/own', 'example/shop-api', 'example/shop-web')
        $found.Folder | Should-BeCollection @($script:Own, $script:Neighbour, (Join-Path $script:Family 'shop-web'))
        $found.IsFound | Should-BeCollection @($true, $true, $false)
    }

    It 'finds the neighbours beside the clone from a linked worktree elsewhere' {
        $clone = New-Repository 'clone'
        $worktree = Join-Path $TestDrive 'elsewhere/deep/worktree'
        git -C $clone worktree add --quiet --detach $worktree

        $found = @(Resolve-DocsCheckNeighbour -Root $worktree -Names 'example/shop-api')

        $found.Folder | Should-BeString (Join-Path (Split-Path -Parent $clone) 'shop-api')
    }

    It 'finds the neighbours beside a folder that is no repository' {
        $folder = New-DocsRepository @{ 'a.md' = '# A' }

        (Resolve-DocsCheckNeighbour -Root $folder -Names 'example/shop-api').Folder |
            Should-BeString (Join-Path $TestDrive 'shop-api')
    }

    It 'reads a neighbour from the folder of -Paths, also when a comma joins two' {
        $api = New-DocsRepository @{ 'a.md' = '# A' }
        $web = New-DocsRepository @{ 'a.md' = '# A' }

        $found = @(Resolve-DocsCheckNeighbour -Root $script:Own -Names 'example/shop-api', 'example/shop-web' -Paths "shop-api=$api,Shop-Web=$web")

        $found[1].Folder | Should-BeString $api
        $found[2].Folder | Should-BeString $web
        $found[2].IsFound | Should-BeTrue
    }

    It 'throws for <Name>' -ForEach @(
        @{ Name = 'an entry without a folder'; Entry = 'shop-api'; Message = '*takes <name>=<folder>*' }
        @{ Name = 'a name that is no neighbour'; Entry = 'other=.'; Message = '*names other, which is no neighbour*' }
        @{ Name = 'a folder that does not exist'; Entry = 'shop-api=./gone'; Message = '*which does not exist*' }
    ) {
        { Resolve-DocsCheckNeighbour -Root $script:Own -Names 'example/shop-api' -Paths $Entry } |
            Should-Throw -ExceptionMessage $Message
    }
}

Describe 'Get-DocsCheckNeighbourResult' {
    It 'accepts <Name>' -ForEach @(
        @{ Name = 'a page'; Text = '[a](https://github.com/example/shop-api/blob/main/docs/guide.md)' }
        @{ Name = 'a heading'; Text = '[a](https://github.com/example/shop-api/blob/main/docs/guide.md#real-heading)' }
        @{ Name = 'a line of a page'; Text = '[a](https://github.com/example/shop-api/blob/main/docs/guide.md?plain=1#L3)' }
        @{ Name = 'a folder'; Text = '[a](https://github.com/example/shop-api/tree/main/docs/)' }
        @{ Name = 'the root'; Text = '[a](https://github.com/example/shop-api/tree/main)' }
        @{ Name = 'another letter case of the repository'; Text = '[a](https://github.com/Example/Shop-API/blob/main/docs/guide.md)' }
        @{ Name = 'a path from the root'; Text = '`../shop-api/docs/guide.md`' }
        @{ Name = 'a path with a line'; Text = 'See (`shop-api/docs/guide.md:3`).' }
        @{ Name = 'a workflow with its commit'; Text = '`example/shop-api/.github/workflows/check.yml@0123abc`' }
    ) {
        $result = Get-NeighbourResult $Text

        $result.Findings | Should-BeCollection @()
        $result.Unchecked | Should-Be 0
    }

    It 'reports <Name>' -ForEach @(
        @{
            Name = 'a page that moved'
            Text = '[a](https://github.com/example/shop-api/blob/main/docs/moved.md)'
            Message = '"https://github.com/example/shop-api/blob/main/docs/moved.md" does not exist in example/shop-api (the letter case counts)'
        }
        @{
            Name = 'a page in the wrong letter case'
            Text = '[a](https://github.com/example/shop-api/blob/main/docs/Guide.md)'
            Message = '"https://github.com/example/shop-api/blob/main/docs/Guide.md" does not exist in example/shop-api (the letter case counts)'
        }
        @{
            Name = 'a heading that is gone'
            Text = '[a](https://github.com/example/shop-api/blob/main/docs/guide.md#lost)'
            Message = 'anchor "#lost" not found in docs/guide.md of example/shop-api'
        }
        @{
            Name = 'a link that leaves the neighbour'
            Text = '[a](https://github.com/example/shop-api/blob/main/../x.md)'
            Message = '"https://github.com/example/shop-api/blob/main/../x.md" leaves example/shop-api'
        }
        @{
            Name = 'a missing path in inline code'
            Text = 'Run `node ../shop-api/tools/gone.mjs --all`.'
            Message = '"../shop-api/tools/gone.mjs" does not exist in example/shop-api (the letter case counts)'
        }
        @{
            Name = 'a missing path in a code block'
            Text = "``````sh`necho example/shop-api/.github/workflows/gone.yml@0123abc`n``````"
            Message = '"example/shop-api/.github/workflows/gone.yml@0123abc" does not exist in example/shop-api (the letter case counts)'
        }
        @{
            Name = 'a missing path without a prefix'
            Text = '`shop-api/docs/gone.md`'
            Message = '"shop-api/docs/gone.md" does not exist in example/shop-api (the letter case counts)'
        }
    ) {
        (Get-NeighbourResult $Text).Findings.Message | Should-BeString $Message -CaseSensitive
    }

    It 'names the page, the line and the rule' {
        $finding = (Get-NeighbourResult "# T`n`n[a](https://github.com/example/shop-api/blob/main/gone.md)`n").Findings

        "$($finding.Path):$($finding.Line): [$($finding.Rule)]" | Should-BeString 'docs/page.md:3: [neighbours]'
    }

    It 'does not follow <Name>' -ForEach @(
        @{ Name = 'a repository that is no neighbour'; Text = '[a](https://github.com/example/unknown/blob/main/x.md) `../unknown/x.md`' }
        @{ Name = 'the same name of another owner'; Text = '[a](https://github.com/other/shop-api/blob/main/gone.md)' }
        @{ Name = 'another branch or a commit'; Text = '[a](https://github.com/example/shop-api/blob/0123abc/gone.md)' }
        @{ Name = 'an issue'; Text = '[a](https://github.com/example/shop-api/issues/1)' }
        @{ Name = 'a placeholder'; Text = '`../shop-api/docs/<name>.md` `../shop-api/docs/*.md` `shop-api/$FILE`' }
        @{ Name = 'a path outside code'; Text = 'The page ../shop-api/docs/gone.md is prose.' }
        @{ Name = 'a link in code'; Text = '`[a](https://github.com/example/shop-api/blob/main/gone.md)`' }
        @{ Name = 'the folder of a neighbour alone'; Text = '`git -C ../shop-api fetch`' }
    ) {
        $result = Get-NeighbourResult $Text

        $result.Findings | Should-BeCollection @()
        $result.Unchecked | Should-Be 0
    }

    It 'takes a path without a prefix for one of this repository when its root has such an entry' {
        $script:Own | Join-Path -ChildPath 'shop-web' | ForEach-Object { $null = New-Item -ItemType Directory -Path $_ }
        try
        {
            (Get-NeighbourResult '`shop-web/gone.md`').Unchecked | Should-Be 0
            (Get-NeighbourResult '`../shop-web/gone.md`').Unchecked | Should-Be 1
        }
        finally
        {
            Remove-Item -LiteralPath (Join-Path $script:Own 'shop-web')
        }
    }

    It 'checks a link to this repository in its own working tree' {
        $address = 'https://github.com/example/own/blob/main/docs'
        $result = Get-NeighbourResult "[a]($address/here.md#here) [b]($address/gone.md) ``../own/docs/here.md``"

        $result.Findings.Message | Should-BeString "`"$address/gone.md`" does not exist in example/own (the letter case counts)"
    }

    It 'counts what leads into a missing neighbour and says so in a notice' {
        $result = Get-NeighbourResult '[a](https://github.com/example/shop-web/blob/main/x.md) `../shop-web/y.md`'

        $result.Findings | Should-BeCollection @()
        $result.Unchecked | Should-Be 2
        "$($result.Notices.Path):$($result.Notices.Line): [$($result.Notices.Rule)]" | Should-BeString 'scripts/checks.json:1: [neighbours]'
        $result.Notices.Message | Should-BeString "notice: 2 link(s) and path(s) into example/shop-web were not checked, because $(Join-Path $script:Family 'shop-web') does not exist"
    }

    It 'gives no notice for a missing neighbour that no page names' {
        (Get-NeighbourResult 'Text.').Notices | Should-BeCollection @()
    }
}
