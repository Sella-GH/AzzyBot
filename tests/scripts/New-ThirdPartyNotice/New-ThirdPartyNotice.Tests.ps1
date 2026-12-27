#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ThirdPartyTestHelpers.ps1')
    Import-ScriptModule 'ThirdPartyNotice'
    $script:Command = Join-Path $script:Scripts 'New-ThirdPartyNotice.ps1'
}

Describe 'New-ThirdPartyNotice.ps1' {
    BeforeAll {
        $script:Base = Join-Path $TestDrive 'app'
        Set-RepositoryFile $Base 'App.proj' '<Project><PropertyGroup><ProjectAssetsFile>project.assets.json</ProjectAssetsFile></PropertyGroup></Project>'
        New-AssetsFile (Join-Path $Base 'project.assets.json') (Join-Path $Base 'packages') @{ 'net1/os-cpu' = @('First/1.0.0') }
        $null = New-PackageFolder (Join-Path $Base 'packages') 'First' '1.0.0' '' @{ 'LICENSE' = 'The licence.' }
        $script:Argument = @(
            '-Project', 'App.proj', '-Output', 'out/NOTICES.txt', '-Product', 'Example App', '-ProductLicence',
            'It is free.'
        )
    }

    It 'writes the file from paths relative to the current location and exits with 0' {
        $run = Invoke-ChildScript $script:Command (@('-Runtime', 'os-cpu') + $Argument) $Base

        $run.ExitCode | Should-Be 0 -Because ($run.Line -join ' | ')
        $run.Line | Should-BeLikeString '1 packages and 1 licence texts are in *NOTICES.txt.'
        $text = [System.IO.File]::ReadAllText((Join-Path $Base 'out/NOTICES.txt'))
        $text | Should-BeLikeString "Example App THIRD-PARTY NOTICES`n`nIt is free. This release also contains*First 1.0.0*The licence.`n`n"
    }

    It 'exits with 1 and says why when it cannot write the file' {
        $run = Invoke-ChildScript $script:Command (@('-Runtime', 'other-cpu') + $Argument) $Base

        $run.ExitCode | Should-Be 1
        ($run.Line -join ' ') | Should-BeLikeString 'Failed: There is no target for other-cpu in *'
    }

    It 'passes every parameter on and warns for each pack that was left out' {
        Mock Export-ThirdPartyNotice { [pscustomobject]@{ Path = 'x'; PackageCount = 2; TextCount = 1; Skipped = @('Work.Ref 1.0.0') } }

        $output = @(
            $parameters = @{
                Project = 'p'
                Runtime = 'r'
                Output = 'o'
                Product = 'n'
                ProductLicence = 'l'
                OptionalPack = 'Work.*'
            }
            & $script:Command @parameters 3>&1 6>&1 |
                ForEach-Object {
                    "$_"
                }
        )

        $LASTEXITCODE | Should-Be 0
        $output | Should-BeCollection @('No licence information for the optional pack Work.Ref 1.0.0. It is left out.', '2 packages and 1 licence texts are in x.')
        Should-Invoke Export-ThirdPartyNotice -Times 1 -Exactly -ParameterFilter {
            $Project -eq 'p' -and $Runtime -eq 'r' -and $Output -eq 'o' -and $Product -eq 'n' -and
            $ProductLicence -eq 'l' -and
            $OptionalPack -eq 'Work.*'
        }
    }
}
