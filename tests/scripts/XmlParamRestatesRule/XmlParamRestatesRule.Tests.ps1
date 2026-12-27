#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ConventionTestHelpers.ps1')
    Import-ScriptModule 'ConventionCheck', 'XmlParamRestatesRule'
}

Describe 'xml-param-restates' {
    It 'reports every tag of a block that only restates its name' {
        $repository = New-RuleRepository 'xml-param-restates' 'param-all' @{ 'A.cs' = @(
                '/// <summary>Reads.</summary>'
                '/// <param name="filePath">The path of the file.</param>'
                '/// <param name="cancellationToken">The cancellation token.</param>'
                'Task Read(string filePath, CancellationToken cancellationToken);'
            )
        }
        Get-Rule $repository | Should-BeCollection @('A.cs:2:xml-param-restates', 'A.cs:3:xml-param-restates')
    }

    It 'keeps a restating tag next to a needed one, because of CS1573' {
        $repository = New-RuleRepository 'xml-param-restates' 'param-mixed' @{ 'A.cs' = @(
                '/// <summary>Reads.</summary>'
                '/// <param name="filePath">The path of the file.</param>'
                '/// <param name="timeout">Seconds, or 0 to wait forever.</param>'
                'Task Read(string filePath, int timeout);'
            )
        }
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'counts a tag over several lines as a needed one' {
        $repository = New-RuleRepository 'xml-param-restates' 'param-multiline' @{ 'A.cs' = @(
                '/// <param name="filePath">The path of the file.</param>'
                '/// <param name="mode">'
                '/// The mode.'
                '/// </param>'
                'void Open(string filePath, int mode);'
            )
        }
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'groups the typeparam tags apart from the param tags' {
        $repository = New-RuleRepository 'xml-param-restates' 'param-type' @{ 'A.cs' = @(
                '/// <summary>Finds.</summary>'
                '/// <typeparam name="TEntity">The entity type.</typeparam>'
                '/// <param name="id">The primary key, 0 is the default row.</param>'
                'TEntity Find<TEntity>(int id);'
            )
        }
        Get-Rule $repository | Should-BeCollection @('A.cs:2:xml-param-restates')
    }

    It 'treats a tag as <Restates> for the words of <Name>: <Text>' -ForEach @(
        @{ Name = 'path'; Text = 'The path.'; Restates = $true }
        @{ Name = 'filePath'; Text = 'The path of the file.'; Restates = $true }
        @{ Name = 'tokens'; Text = 'A token.'; Restates = $true }
        @{ Name = 'logger'; Text = 'The logger instance to use.'; Restates = $true }
        @{ Name = 'HttpClient'; Text = 'The HTTP client.'; Restates = $true }
        @{ Name = 'user_id'; Text = 'The ID of the user.'; Restates = $true }
        @{ Name = 'value'; Text = 'The value.'; Restates = $true }
        @{ Name = 'cancellationToken'; Text = 'A token to observe cancellation requests.'; Restates = $false }
        @{ Name = 'path'; Text = 'The path of the file.'; Restates = $false }
        @{ Name = 'id'; Text = 'The identifier.'; Restates = $false }
        @{ Name = 'timeout'; Text = 'Seconds, or 0 to wait forever.'; Restates = $false }
    ) {
        Test-ParamRestatesName -Name $Name -Text $Text | Should-Be $Restates
    }
}
