#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'LocalCheckWorkflowExpression', 'LocalCheckWorkflowReader'
}

Describe 'Get-WorkflowExpression' {
    BeforeAll {
        # The entry of the key a
        function script:Get-Entry
        {
            [CmdletBinding()]
            [OutputType([pscustomobject])]
            param([string[]]$Line)

            return (Read-WorkflowDocument -Path 'a.yml' -Lines $Line).ByPath['a']
        }
    }

    It 'gives each expression with the line where it starts' {
        $found = @(Get-WorkflowExpression -WorkflowEntry (Get-Entry 'a: |', '  ${{ b }} ${{ ''}}'' }}', '  ${{', '  c }}'))
        $found.Index | Should-BeCollection @(1, 1, 2)
        $found[1].Body | Should-BeString ' ''}}'' '
    }

    It 'takes the whole value of a condition without braces' {
        (Get-WorkflowExpression -WorkflowEntry (Get-Entry 'a: b == c') -Condition).Body | Should-BeString 'b == c'
        Get-WorkflowExpression -WorkflowEntry (Get-Entry 'a: b == c') | Should-BeCollection @()
    }
}

Describe 'Get-ExpressionCode' {
    It 'empties each text' {
        Get-ExpressionCode -Body 'a(''b''''c'', d, ''e'')' | Should-BeString 'a('''', d, '''')'
    }
}

Describe 'Test-WorkflowChoice' {
    It 'finds a choice inside brackets and arguments' {
        Test-WorkflowChoice -Body 'a[b && ''c'' || ''d'']' | Should-BeTrue
        Test-WorkflowChoice -Body 'e(f, (g && h || i), j)' | Should-BeTrue
    }

    It 'does not stop at a bracket too many' {
        Test-WorkflowChoice -Body 'a) && b || c' | Should-BeTrue
    }
}

Describe 'Get-WorkflowSecretRead' {
    It 'names what is read of the secrets' {
        Get-WorkflowSecretRead -Body 'secrets.A || secrets[''B''] || secrets[a.b] || toJSON(secrets) || secrets.*' |
            Should-BeCollection @('secrets.A', 'secrets[''B'']', 'secrets[...]', 'secrets', 'secrets.*')
    }

    It 'gives nothing for <Body>' -ForEach @(
        @{ Body = 'secrets.GITHUB_TOKEN' }
        @{ Body = 'secrets[''GITHUB_TOKEN'']' }
        @{ Body = 'needs.a.outputs.secrets' }
        @{ Body = '''secrets.A''' }
    ) {
        Get-WorkflowSecretRead -Body $Body | Should-BeCollection @()
    }
}
