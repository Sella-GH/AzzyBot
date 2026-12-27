#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'SarifFilter'
}

Describe 'Read-SarifFilter' {
    It 'reads signs, rule globs and counts, and leaves out comments and blank lines' {
        $path = Join-Path $TestDrive 'filter.txt'
        Set-Content -Path $path -Value @('# reason', '', '-**/obj/**', '+**/obj/**/SampleVersion.g.cs', 'src/A.cs', '-src/B.cs:cs/rule =2')
        $filter = @(Read-SarifFilter -Path $path)
        $filter.Count | Should-Be 4
        $filter[0].Include | Should-BeFalse
        $filter[1].Include | Should-BeTrue
        $filter[2].Include | Should-BeTrue
        $filter[3].Text | Should-BeString '-src/B.cs:cs/rule'
        $filter[3].Line | Should-Be 6
        $filter[3].Count | Should-Be 2
        $filter[0].Count | Should-BeNull
    }

    It 'refuses <Line>' -ForEach @(
        @{ Line = '-a.cs:cs/x:y'; Message = '*is no filter line*' }
        @{ Line = '-a.cs:cs/x # reason'; Message = '*is no filter line*' }
        @{ Line = '+a.cs:cs/x =1'; Message = '*a count belongs to an entry that removes results*' }
    ) {
        $path = Join-Path $TestDrive 'bad.txt'
        Set-Content -Path $path -Value $Line
        { Read-SarifFilter -Path $path } | Should-Throw -ExceptionMessage $Message
    }
}

Describe 'A folder whose name is a pattern' {
    It 'reads the filter and the results in it and writes them back' {
        $folder = Join-Path $TestDrive 'run[1]'
        $null = New-Item -ItemType Directory -Path $folder
        $filterPath = Join-Path $folder 'filter.txt'
        Set-Content -LiteralPath $filterPath -Value '-**/obj/**'
        $path = Join-Path $folder 'a.sarif'
        $sarif = @{
            runs = @(
                @{
                    tool = @{ driver = @{} }
                    results = @(
                        @{
                            ruleId = 'R1'
                            message = @{ text = 'obj' }
                            locations = @(@{ physicalLocation = @{ artifactLocation = @{ uri = 'src/obj/B.cs' } } })
                        }
                    )
                }
            )
        }
        Set-Content -LiteralPath $path -Value (ConvertTo-Json -InputObject $sarif -Depth 20)

        $result = Update-SarifResult -Path $path -Filter @(Read-SarifFilter -Path $filterPath)

        $result.Removed.Count | Should-Be 1
        (Get-Content -Raw -LiteralPath $path | ConvertFrom-Json).runs[0].results | Should-BeCollection @()
    }
}

Describe 'Get-SarifFilterEntry' {
    BeforeAll {
        $path = Join-Path $TestDrive 'filter.txt'
        Set-Content -Path $path -Value @('-**/obj/**', '+**/obj/**/SampleVersion.g.cs', '-src/Sample/**:cs/linq/missed-*')
        $script:filter = @(Read-SarifFilter -Path $path)
    }

    It 'lets the last matching line decide <Uri> <Rule>' -ForEach @(
        @{ Uri = 'src/obj/B.cs'; Rule = 'cs/x'; Expected = 0 }
        @{ Uri = 'artifacts/obj/X/SampleVersion.g.cs'; Rule = 'cs/x'; Expected = 1 }
        @{ Uri = 'src/Sample/Http/A.cs'; Rule = 'cs/linq/missed-where'; Expected = 2 }
        @{ Uri = 'src\Sample\Http\A.cs'; Rule = 'cs/linq/missed-select'; Expected = 2 }
        @{ Uri = 'src/Sample/obj/Release/.NETCoreApp,Version=v10.0.AssemblyAttributes.cs'; Rule = 'cs/x'; Expected = 0 }
    ) {
        Get-SarifFilterEntry -Filter $script:filter -Uri $Uri -Rule $Rule | Should-Be $script:filter[$Expected]
    }

    It 'matches no line for <Uri> <Rule>' -ForEach @(
        @{ Uri = 'src/Sample.Analysers/A.cs'; Rule = 'cs/linq/missed-where' }
        @{ Uri = 'src/Sample/A.cs'; Rule = 'cs/path-combine' }
        @{ Uri = 'src/C.g.cs'; Rule = 'cs/x' }
    ) {
        Get-SarifFilterEntry -Filter $script:filter -Uri $Uri -Rule $Rule | Should-BeNull
    }
}

Describe 'Update-SarifResult' {
    It 'drops the results that the filter removes, keeps the rest and names the entry of each removed result, and writes the file back' {
        $sarif = @{
            runs = @(@{
                    tool = @{ driver = @{ rules = @(@{ id = 'R1'; defaultConfiguration = @{ level = 'error' } }) } }
                    results = @(
                        @{
                            ruleId = 'R1'
                            ruleIndex = 0
                            message = @{ text = 'kept' }
                            locations = @(
                                @{
                                    physicalLocation = @{
                                        artifactLocation = @{ uri = 'src/A.cs' }
                                        region = @{ startLine = 4 }
                                    }
                                }
                            )
                        }
                        @{
                            ruleId = 'R1'
                            ruleIndex = 0
                            message = @{ text = 'obj' }
                            locations = @(
                                @{
                                    physicalLocation = @{
                                        artifactLocation = @{ uri = 'src/obj/B.cs' }
                                        region = @{ startLine = 1 }
                                    }
                                }
                            )
                        }
                        @{
                            ruleId = 'R1'
                            ruleIndex = 0
                            message = @{ text = 'generated' }
                            locations = @(
                                @{
                                    physicalLocation = @{
                                        artifactLocation = @{ uri = 'src/C.g.cs' }
                                        region = @{ startLine = 1 }
                                    }
                                }
                            )
                        }
                        @{
                            ruleId = 'R1'
                            ruleIndex = 0
                            message = @{ text = 'framework' }
                            locations = @(
                                @{
                                    physicalLocation = @{
                                        artifactLocation = @{ uri = 'artifacts/obj/X/Json.g.cs' }
                                        region = @{ startLine = 1 }
                                    }
                                }
                            )
                        }
                        @{
                            ruleId = 'R1'
                            ruleIndex = 0
                            message = @{ text = 'version' }
                            locations = @(
                                @{
                                    physicalLocation = @{
                                        artifactLocation = @{ uri = 'artifacts/obj/X/SampleVersion.g.cs' }
                                        region = @{ startLine = 2 }
                                    }
                                }
                            )
                        }
                        @{
                            ruleId = 'R1'
                            ruleIndex = 0
                            message = @{ text = 'listed' }
                            locations = @(
                                @{
                                    physicalLocation = @{
                                        artifactLocation = @{ uri = 'src/D.cs' }
                                        region = @{ startLine = 7 }
                                    }
                                }
                            )
                        }
                        @{ ruleId = 'R1'; ruleIndex = 0; message = @{ text = 'no location' } }
                        @{
                            ruleId = 'R1'
                            ruleIndex = 0
                            message = @{ text = 'one location stays' }
                            locations = @(
                                @{
                                    physicalLocation = @{
                                        artifactLocation = @{ uri = 'src/obj/E.cs' }
                                        region = @{ startLine = 3 }
                                    }
                                },
                                @{
                                    physicalLocation = @{
                                        artifactLocation = @{ uri = 'src/E.cs' }
                                        region = @{ startLine = 5 }
                                    }
                                }
                            )
                        }
                    )
                })
        }
        $path = Join-Path $TestDrive 'a.sarif'
        $sarif | ConvertTo-Json -Depth 20 | Set-Content $path
        $filterPath = Join-Path $TestDrive 'filter.txt'
        Set-Content -Path $filterPath -Value @('-**/obj/**', '+**/obj/**/SampleVersion.g.cs', '-src/D.cs:R1 =1')
        $filter = @(Read-SarifFilter -Path $filterPath)

        $result = Update-SarifResult -Path $path -Filter $filter

        @($result.Kept | ForEach-Object Location) |
            Should-BeCollection @('src/A.cs:4', 'src/C.g.cs:1', 'artifacts/obj/X/SampleVersion.g.cs:2', ':', 'src/E.cs:5')
        $result.Kept[0].Level | Should-BeString 'error'
        @($result.Removed | ForEach-Object Location) |
            Should-BeCollection @('src/obj/B.cs:1', 'artifacts/obj/X/Json.g.cs:1', 'src/D.cs:7', 'src/obj/E.cs:3')
        $result.Removed[2].Entry | Should-Be $filter[2]
        $written = @((Get-Content -Raw $path | ConvertFrom-Json).runs[0].results)
        $written.Count | Should-Be 5
        @($written[4].locations).Count | Should-Be 1
    }
}

Describe 'Get-SarifFilterCountProblem' {
    BeforeAll {
        $path = Join-Path $TestDrive 'filter.txt'
        Set-Content -Path $path -Value @('-**/obj/**', '-src/A.cs:R1 =2', '-src/B.cs:R2 =1')
        $script:filter = @(Read-SarifFilter -Path $path)
    }

    It 'accepts entries that removed as many results as they count, and ignores entries without a count' {
        $removed = @(
            [pscustomobject]@{ Entry = $script:filter[0] }
            [pscustomobject]@{ Entry = $script:filter[1] }
            [pscustomobject]@{ Entry = $script:filter[1] }
            [pscustomobject]@{ Entry = $script:filter[2] }
        )
        Get-SarifFilterCountProblem -Filter $script:filter -Removed $removed | Should-BeCollection @()
    }

    It 'names an entry that removed more results than it counts, and one that removed fewer' {
        $removed = @(
            [pscustomobject]@{ Entry = $script:filter[1] }
            [pscustomobject]@{ Entry = $script:filter[1] }
            [pscustomobject]@{ Entry = $script:filter[1] }
        )
        $problems = @(Get-SarifFilterCountProblem -Filter $script:filter -Removed $removed)
        $problems.Count | Should-Be 2
        $problems[0] | Should-MatchString "line 2 '-src/A.cs:R1' expects 2 result\(s\) and removed 3"
        $problems[1] | Should-MatchString "line 3 '-src/B.cs:R2' expects 1 result\(s\) and removed 0"
    }
}

Describe 'The SARIF filter of the repository' {
    It 'reads without an error' -Skip:(-not (Test-Path (Join-Path $PSScriptRoot '../../../.github/codeql/sarif-filter.txt'))) {
        Read-SarifFilter -Path (Join-Path $PSScriptRoot '../../../.github/codeql/sarif-filter.txt') | Should-NotBeNull
    }
}
