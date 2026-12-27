#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckDocfx', 'LocalCheckRun', 'LocalCheckDefinition'

    function New-SiteFolder
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string[]]$Menu = @(), [string[]]$Guide = @())

        $root = Join-Path $TestDrive "site [$([guid]::NewGuid().ToString('N'))]"
        $null = [System.IO.Directory]::CreateDirectory("$root/docs/site/api")
        [System.IO.File]::WriteAllLines("$root/docs/site/toc.yml", $Menu)
        if ($Guide.Count -gt 0)
        {
            $null = [System.IO.Directory]::CreateDirectory("$root/docs/300-guides")
        }
        foreach ($name in $Guide)
        {
            [System.IO.File]::WriteAllText("$root/docs/300-guides/$name", "# Title`n")
        }

        return $root
    }
}

Describe 'Get-DocfxMenuGap' {
    It 'finds nothing when the menu names every guide' {
        $root = New-SiteFolder -Guide 'a.md', 'b.md', 'c.md', 'd.md', 'e.md', 'f.md' -Menu @(
            '- name: Start'
            '  items:'
            '  - name: A'
            '    href: ../300-guides/a.md'
            "  - href: '../300-guides/b.md'"
            '    name: B'
            '- name: C'
            '  topicHref: "../300-guides/c.md" # with a comment'
            '- name: D'
            '  href: ../300-guides/d.md#a-step'
            '- name: E'
            '  href: "../300-guides/e.md#a-step"'
            '- name: F'
            "  href: '../300-guides/f.md?tabs=windows#a-step' # with a comment"
        )

        @(Get-DocfxMenuGap -Root $root) | Should-BeCollection @()
    }

    It 'names each guide that is missing in the menu' {
        $root = New-SiteFolder -Guide 'a.md', 'b.md', 'c.md' -Menu '- name: A', '  href: ../300-guides/a.md'

        @(Get-DocfxMenuGap -Root $root) | Should-BeCollection @('docs/300-guides/b.md', 'docs/300-guides/c.md')
    }

    It 'does not take <Line> for the guide' -ForEach @(
        @{ Line = '  href: ../300-guides/A.md' }
        @{ Line = '  # href: ../300-guides/a.md' }
        @{ Line = '  name: ../300-guides/a.md' }
        @{ Line = '  href: a.md' }
    ) {
        $root = New-SiteFolder -Guide 'a.md' -Menu '- name: A', $Line

        @(Get-DocfxMenuGap -Root $root) | Should-BeCollection @('docs/300-guides/a.md')
    }

    It 'finds nothing in a repository without guides' {
        @(Get-DocfxMenuGap -Root (New-SiteFolder -Menu '- name: API', '  href: api/')) | Should-BeCollection @()
    }
}

Describe 'The steps for DocFX' {
    BeforeEach {
        $script:Log = New-LogFile
        $script:Commands = [System.Collections.Generic.List[string]]::new()
        $script:FailOn = 'nothing'
        Mock -ModuleName LocalCheckCommon Invoke-Logged {
            $line = "$FilePath $($Arguments -join ' ')"
            $script:Commands.Add($line)

            return ($line -clike "*$($script:FailOn)*") ? 3 : 0
        }
        Mock -ModuleName LocalCheckDocfx Invoke-Logged {
            $line = "$FilePath $($Arguments -join ' ')"
            $script:Commands.Add($line)

            return ($line -clike "*$($script:FailOn)*") ? 3 : 0
        }
    }

    It 'restores the tools' {
        (Invoke-DocfxRestoreStep (New-TestContext) $Log).Status | Should-BeString 'PASS'
        $Commands | Should-BeCollection @('dotnet tool restore')
    }

    It 'builds the library, deletes the old pages of the reference and keeps the page written by hand' {
        $root = New-SiteFolder
        foreach ($name in 'Old.Type.yml', '.manifest', 'index.md')
        {
            [System.IO.File]::WriteAllText("$root/docs/site/api/$name", '')
        }

        $result = Invoke-DocfxMetadataStep (New-TestContext -Root $root) $Log -Project 'src/A/A.csproj'

        $result.Status | Should-BeString 'PASS'
        $Commands | Should-BeCollection @(
            'dotnet build src/A/A.csproj -c Release --no-incremental -warnaserror'
            'dotnet docfx metadata docs/site/docfx.json --warningsAsErrors'
        )
        @(Get-ChildItem -LiteralPath "$root/docs/site/api" -Force).Name | Should-BeCollection @('index.md')
    }

    It 'stops before the reference when the library does not build' {
        $script:FailOn = 'dotnet build'
        $result = Invoke-DocfxMetadataStep (New-TestContext -Root (New-SiteFolder)) $Log -Project 'src/A/A.csproj'

        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'the build of src/A/A.csproj failed with exit code 3'
        $Commands.Count | Should-Be 1
    }

    It 'builds the site with warnings as errors' {
        $root = New-SiteFolder -Guide 'a.md' -Menu '- name: A', '  href: ../300-guides/a.md'

        (Invoke-DocfxBuildStep (New-TestContext -Root $root) $Log).Status | Should-BeString 'PASS'
        $Commands | Should-BeCollection @('dotnet docfx build docs/site/docfx.json --warningsAsErrors')
    }

    It 'fails when DocFX fails and says whether the menu has a gap too' {
        $script:FailOn = 'docfx build'
        $complete = New-SiteFolder -Guide 'a.md' -Menu '- name: A', '  href: ../300-guides/a.md'
        $gap = New-SiteFolder -Guide 'a.md' -Menu '- name: A', '  href: index.md'

        $result = Invoke-DocfxBuildStep (New-TestContext -Root $complete) $Log
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'exit code 3'

        $result = Invoke-DocfxBuildStep (New-TestContext -Root $gap) $Log
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'exit code 3, not in the menu docs/site/toc.yml: docs/300-guides/a.md'
    }

    It 'fails when only the menu has a gap, with the guide in the log' {
        $root = New-SiteFolder -Guide 'a.md' -Menu '- name: Home', '  href: index.md'

        $result = Invoke-DocfxBuildStep (New-TestContext -Root $root) $Log
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'not in the menu docs/site/toc.yml: docs/300-guides/a.md'
        [System.IO.File]::ReadAllLines($Log) | Should-ContainCollection $result.Detail
    }
}
