# The import graph of the scripts and their Pester tests: which files depend on a changed file, and so which folders of tests/scripts a change reaches, and the names of files that a test gives outside the forms that the graph reads.
# LocalCheckParts.psm1 asks it for the Pester folders of a change, and docs/500-operations/090-choice-of-the-script-tests.md#the-test-graph describes it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')

$script:TestRoot = 'tests/scripts'
$script:TestFilePattern = '\.psm?1$'

# The folder whose guard reads every test file of tests/scripts, so a change to any of them reaches it
$script:GuardFolder = 'LocalCheckTestGraph'

# A test that reads the repository can check the module without naming it in a form that the graph reads
$script:ProjectPath = 'scripts/LocalCheckProject.psm1'

# The comment that says that a string only looks like the name of a script
$script:WaiverPattern = '^#\s*test-graph:\s*(?<kind>allow-data|allow-file)(?:\s+-\s+(?<reason>\S.*))?\s*\z'

function Test-RepositoryRead
{
    <#
    .SYNOPSIS
    Whether a test file reads the repository around it, so that its result depends on more than the files that it names.
    .DESCRIPTION
    It does with $Root, which TestHelpers.ps1 gives every test, with $Scripts outside Join-Path with a constant name, and with a path that leaves tests/scripts, such as ../../../.github.
    The spelling of $Root counts, because $root is a folder of the test itself.
    The file that sets $script:Root only gives it to the others.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.Ast]$Ast
    )

    $isGiven = $Ast.Find({
            param($node)
            $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
            $node.Left.Extent.Text -ceq '$script:Root'
        }, $true)
    if ($isGiven)
    {
        return $false
    }
    $read = $Ast.Find({
            param($node)
            if ($node -is [System.Management.Automation.Language.StringConstantExpressionAst])
            {
                return $node.Value -match '^\.\.[\\/]\.\.[\\/]'
            }
            if ($node -isnot [System.Management.Automation.Language.VariableExpressionAst])
            {
                return $false
            }
            $name = $node.VariablePath.UserPath -replace '^script:', ''
            $call = $node.Parent
            $isNamed = $call -is [System.Management.Automation.Language.CommandAst] -and
            $call.GetCommandName() -eq 'Join-Path' -and $call.CommandElements.Count -eq 3 -and
            $call.CommandElements[2] -is [System.Management.Automation.Language.StringConstantExpressionAst]

            return $name -ceq 'Root' -or ($name -ceq 'Scripts' -and -not $isNamed)
        }, $true)

    return $null -ne $read
}

function Get-ReferencedLeaf
{
    <#
    .SYNOPSIS
    The file names that a script or module names in the arguments of Import-Module, Import-ScriptModule, Join-Path and a dot-source.
    .DESCRIPTION
    Only a string constant in those arguments counts, never a comment or a string elsewhere, and its last segment after / or \ is the name.
    A name that Import-ScriptModule takes also counts with .psm1, because the helper takes a module name without the extension.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Leaf, the names, and ReadsRepository of Test-RepositoryRead, or $null when the file does not parse.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$null, [ref]$errors)
    if ($errors.Count -gt 0)
    {
        return $null
    }
    $commands = $ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.CommandAst] -and
            ($node.InvocationOperator -eq 'Dot' -or
            $node.GetCommandName() -in @('Import-Module', 'Import-ScriptModule', 'Join-Path'))
        }, $true)
    $leaves = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($command in $commands)
    {
        $isModuleName = $command.GetCommandName() -eq 'Import-ScriptModule'
        $elements = if ($command.InvocationOperator -eq 'Dot') { $command.CommandElements }
        else { @($command.CommandElements | Select-Object -Skip 1) }
        foreach ($element in $elements)
        {
            foreach ($constant in $element.FindAll({
                        param($node)
                        $node -is [System.Management.Automation.Language.StringConstantExpressionAst]
                    }, $true))
            {
                $isCommandName = $constant.Parent -is [System.Management.Automation.Language.CommandAst] -and
                $constant.Parent.InvocationOperator -ne 'Dot' -and $constant.Parent.CommandElements[0] -eq $constant
                $leaf = @($constant.Value -split '[\\/]')[-1]
                if ($isCommandName -or -not $leaf)
                {
                    continue
                }
                $null = $leaves.Add($leaf)
                if ($isModuleName -and $leaf -notmatch '\.psm1\z')
                {
                    $null = $leaves.Add("$leaf.psm1")
                }
            }
        }
    }

    return [pscustomobject]@{
        Leaf = [string[]]@($leaves)
        ReadsRepository = Test-RepositoryRead -Ast $ast
    }
}

function Get-LocalCheckScriptGraph
{
    <#
    .SYNOPSIS
    The graph of the files of scripts/, tests/scripts/ and PSScriptAnalyzerSettings.psd1: for each file the names of the files that it refers to.
    .DESCRIPTION
    The files are those that git lists as tracked or as untracked and not ignored, read from the working tree, so a file that was deleted is no node.
    Only a .ps1, .psm1 or .psd1 file refers to others.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Root, Valid, which is false when git could not list the files or one of them does not parse, Node, a dictionary from the path to the names it refers to, and ReadsRepository, the test files whose result depends on more than those names.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $node = [System.Collections.Generic.Dictionary[string, string[]]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $readsRepository = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $listing = @('ls-files', '--cached', '--others', '--exclude-standard', '--', 'scripts', $script:TestRoot,
        'PSScriptAnalyzerSettings.psd1')
    $listed = Invoke-Git -Path $Root -ArgumentList $listing -OnFailure Null -UnquotedPaths
    $valid = $null -ne $listed
    foreach ($file in @($listed))
    {
        $full = Join-Path $Root $file
        if (-not (Test-Path -LiteralPath $full -PathType Leaf))
        {
            continue
        }
        $leaves = @()
        if ($file -match '\.ps(m?1|d1)$')
        {
            $read = Get-ReferencedLeaf -Path $full
            if ($null -eq $read)
            {
                $valid = $false
            }
            else
            {
                $leaves = $read.Leaf
                if ($read.ReadsRepository -and $file -like "$script:TestRoot/*")
                {
                    $null = $readsRepository.Add($file)
                }
            }
        }
        $node[$file] = [string[]]@($leaves)
    }

    return [pscustomobject]@{ Root = $Root; Valid = $valid; Node = $node; ReadsRepository = $readsRepository }
}

function Get-LocalCheckDependent
{
    <#
    .SYNOPSIS
    The files of the graph that are a changed path or depend on one, directly or through other files, sorted.
    .DESCRIPTION
    A file depends on a changed path when it names the file name of that path, which is why a deleted path still reaches the files that name it.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Graph,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Changed
    )

    $leafOf = { param([string]$File) @($File -split '/')[-1] }
    $reached = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $queue = [System.Collections.Generic.Queue[string]]::new()
    foreach ($path in $Changed)
    {
        if ($Graph.Node.ContainsKey($path))
        {
            $null = $reached.Add($path)
        }
        $leaf = & $leafOf $path
        if ($seen.Add($leaf))
        {
            $queue.Enqueue($leaf)
        }
    }
    while ($queue.Count -gt 0)
    {
        $leaf = $queue.Dequeue()
        foreach ($entry in $Graph.Node.GetEnumerator())
        {
            if ($leaf -in $entry.Value -and $reached.Add($entry.Key))
            {
                $dependentLeaf = & $leafOf $entry.Key
                if ($seen.Add($dependentLeaf))
                {
                    $queue.Enqueue($dependentLeaf)
                }
            }
        }
    }

    return [string[]]@($reached | Sort-Object -Culture 'en-US')
}

function Get-LocalCheckUsedFile
{
    <#
    .SYNOPSIS
    The given files of the graph and every file that they use, directly or through other files, sorted.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Graph,

        [Parameter(Mandatory)]
        [string[]]$Paths
    )

    $pathsOfLeaf = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.List[string]]]::new(
        [System.StringComparer]::OrdinalIgnoreCase)
    foreach ($file in $Graph.Node.Keys)
    {
        $leaf = @($file -split '/')[-1]
        if (-not $pathsOfLeaf.ContainsKey($leaf))
        {
            $pathsOfLeaf[$leaf] = [System.Collections.Generic.List[string]]::new()
        }
        $pathsOfLeaf[$leaf].Add($file)
    }
    $used = [System.Collections.Generic.HashSet[string]]::new($Paths, [System.StringComparer]::OrdinalIgnoreCase)
    $queue = [System.Collections.Generic.Queue[string]]::new($Paths)
    while ($queue.Count -gt 0)
    {
        foreach ($leaf in $Graph.Node[$queue.Dequeue()] | Where-Object { $pathsOfLeaf.ContainsKey($_) })
        {
            foreach ($file in $pathsOfLeaf[$leaf] | Where-Object { $used.Add($_) })
            {
                $queue.Enqueue($file)
            }
        }
    }

    return [string[]]@($used | Sort-Object -Culture 'en-US')
}

function Get-LocalCheckTestFolder
{
    <#
    .SYNOPSIS
    The folders of tests/scripts/ that a change reaches: the folder of a changed path and the folder of every file that depends on one, sorted.
    .DESCRIPTION
    A changed .ps1 or .psm1 file of tests/scripts/ also reaches tests/scripts/LocalCheckTestGraph, whose guard reads every test file.
    The module of the project and a path that the graph does not hold, such as .gitignore, reach every test that reads the repository.
    Only a folder that exists counts.
    A file that does not parse, or a list of files that git could not give, reaches every folder, which is the result tests/scripts.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Graph,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Changed
    )

    if (-not $Graph.Valid)
    {
        return [string[]]@($script:TestRoot)
    }
    $paths = @($Changed) + @(Get-LocalCheckDependent -Graph $Graph -Changed $Changed)
    $forReader = @($Changed | Where-Object {
            $_ -eq $script:ProjectPath -or
            ($_ -notlike 'scripts/*' -and $_ -notlike "$script:TestRoot/*" -and -not $Graph.Node.ContainsKey($_))
        })
    if ($forReader.Count -gt 0 -and $Graph.ReadsRepository.Count -gt 0)
    {
        $paths += @(Get-LocalCheckDependent -Graph $Graph -Changed ([string[]]@($Graph.ReadsRepository)))
    }
    $names = [System.Collections.Generic.List[string]]::new()
    $names.AddRange([string[]]@(
            $paths | Where-Object { $_ -like "$script:TestRoot/*/*" } | ForEach-Object { @($_ -split '/')[2] }))
    if (@($Changed | Where-Object { $_ -like "$script:TestRoot/*" -and $_ -match $script:TestFilePattern }).Count -gt 0)
    {
        $names.Add($script:GuardFolder)
    }
    $folders = @($names | Sort-Object -Culture 'en-US' -CaseSensitive -Unique |
            Where-Object { Test-Path -LiteralPath (Join-Path $Graph.Root "$script:TestRoot/$_") -PathType Container })

    return [string[]]@(foreach ($folder in $folders) { "$script:TestRoot/$folder" })
}

function Test-ExemptString
{
    <#
    .SYNOPSIS
    Whether a string of a test names nothing that the test reads.
    .DESCRIPTION
    It is the title or a tag of Describe, Context or It, a string in the -ParameterFilter of a mock, which compares an argument, or the name of a file that the test writes to a repository of its own: the key of a hashtable or an argument of Set-RepositoryFile.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.Ast]$String
    )

    if ($String.Parent -is [System.Management.Automation.Language.CommandAst] -and
        $String.Parent.GetCommandName() -in @('Describe', 'Context', 'It', 'Set-RepositoryFile'))
    {
        return $true
    }
    if ($String.Parent -is [System.Management.Automation.Language.HashtableAst])
    {
        return $true
    }
    for ($node = $String.Parent; $null -ne $node; $node = $node.Parent)
    {
        if ($node -isnot [System.Management.Automation.Language.ScriptBlockExpressionAst])
        {
            continue
        }
        if ($node.Parent -is [System.Management.Automation.Language.CommandParameterAst])
        {
            $parameter = $node.Parent
        }
        elseif ($node.Parent -is [System.Management.Automation.Language.CommandAst])
        {
            $elements = $node.Parent.CommandElements
            $index = $elements.IndexOf($node)
            $parameter = if ($index -gt 0) { $elements[$index - 1] } else { $null }
        }
        else
        {
            continue
        }
        if ($parameter -is [System.Management.Automation.Language.CommandParameterAst] -and $parameter.ParameterName -eq 'ParameterFilter')
        {
            return $true
        }
    }

    return $false
}

function Get-ScriptFileName
{
    <#
    .SYNOPSIS
    The names and the extensions of the paths that a test can read as a file of scripts/.
    .DESCRIPTION
    A file below a subfolder of scripts/ counts only when it is a PowerShell file.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Name and Extension, two sets that ignore the case.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$File
    )

    $name = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $extension = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($entry in $File | Where-Object { $_ -match '^scripts/(?:[^/]+|.+\.ps(?:m?1|d1))\z' })
    {
        $leaf = @($entry -split '/')[-1]
        $null = $name.Add($leaf)
        $null = $extension.Add([System.IO.Path]::GetExtension($leaf))
    }

    return [pscustomobject]@{ Name = $name; Extension = $extension }
}

function Find-LocalCheckHiddenName
{
    <#
    .SYNOPSIS
    The strings of the test files of tests/scripts/ that name a file of scripts/ where the graph does not read it, each with its file and line, sorted.
    .DESCRIPTION
    A string names a file when its last segment after / or \ is the name of a file of scripts/ in the graph and the graph has no edge from the test file to that name, because the test names it only outside Import-Module, Import-ScriptModule, Join-Path and a dot-source.
    A string with a variable or an expression counts when it ends in the extension of a file of scripts/, in those forms as well, because the graph cannot read a path that is built.
    A file below a subfolder of scripts/ counts only when it is a PowerShell file, because a test names files of its own that are called the same, such as a MIT.txt or a Directory.Build.props.
    The title or a tag of Describe, Context or It, a string in the -ParameterFilter of a mock and the name of a file that the test writes itself do not count.
    A test file is a .ps1 or .psm1 file of tests/scripts/.
    .PARAMETER Recorded
    The paths of scripts/checked-files.sha256. A test file among them was checked beside these files alone, so it cannot mean another file of scripts/.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with File, Line, Name, the text of the string, and IsChance, which is true when a recorded test file has the name of a file that is not recorded.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Graph,

        [AllowEmptyCollection()]
        [string[]]$Recorded = @()
    )

    $every = Get-ScriptFileName -File @($Graph.Node.Keys)
    $checked = Get-ScriptFileName -File $Recorded
    $found = foreach ($file in @($Graph.Node.Keys |
                Where-Object { $_ -like "$script:TestRoot/*" -and $_ -match $script:TestFilePattern }))
    {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile(
            (Join-Path $Graph.Root $file), [ref]$null, [ref]$null)
        $strings = $ast.FindAll({
                param($node)
                ($node -is [System.Management.Automation.Language.StringConstantExpressionAst] -or
                $node -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) -and
                $node.Parent -isnot [System.Management.Automation.Language.ExpandableStringExpressionAst]
            }, $true)
        foreach ($string in $strings)
        {
            $leaf = @($string.Value -split '[\\/]')[-1]
            $isBuilt = $string -is [System.Management.Automation.Language.ExpandableStringExpressionAst] -and
            $string.NestedExpressions.Count -gt 0
            $isNamed = {
                param([pscustomobject]$Known)
                if ($isBuilt) { $Known.Extension.Contains([System.IO.Path]::GetExtension($leaf)) }
                else { $Known.Name.Contains($leaf) }
            }
            $counts = (& $isNamed $every) -and ($isBuilt -or $leaf -notin $Graph.Node[$file])
            if ($counts -and -not (Test-ExemptString -String $string))
            {
                [pscustomobject]@{
                    File = $file
                    Line = $string.Extent.StartLineNumber
                    Name = $string.Value
                    IsChance = $file -in $Recorded -and -not (& $isNamed $checked)
                }
            }
        }
    }

    return [pscustomobject[]]@($found | Sort-Object File, Line)
}

function Get-LocalCheckGraphProblem
{
    <#
    .SYNOPSIS
    What the test files of tests/scripts/ do that would let the graph miss a test, one line with file and line for each.
    .DESCRIPTION
    It is a string of Find-LocalCheckHiddenName without a waiver, unless it has the name by chance, a waiver without a reason, and a waiver that no string needs.
    The comment "# test-graph: allow-data - <reason>" on the line or the line above waives a string that is data and not a file that the test reads.
    The comment "# test-graph: allow-file - <reason>" waives every string of its file.
    .PARAMETER Recorded
    The paths of scripts/checked-files.sha256, as Find-LocalCheckHiddenName takes them.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Graph,

        [AllowEmptyCollection()]
        [string[]]$Recorded = @()
    )

    $hidden = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.List[pscustomobject]]]::new(
        [System.StringComparer]::Ordinal)
    foreach ($name in Find-LocalCheckHiddenName -Graph $Graph -Recorded $Recorded)
    {
        if (-not $hidden.ContainsKey($name.File))
        {
            $hidden[$name.File] = [System.Collections.Generic.List[pscustomobject]]::new()
        }
        $hidden[$name.File].Add($name)
    }
    $problems = foreach ($file in @($Graph.Node.Keys |
                Where-Object { $_ -like "$script:TestRoot/*" -and $_ -match $script:TestFilePattern } | Sort-Object))
    {
        $tokens = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile(
            (Join-Path $Graph.Root $file), [ref]$tokens, [ref]$null)
        $names = @(if ($hidden.ContainsKey($file)) { $hidden[$file] })
        $waived = [System.Collections.Generic.HashSet[object]]::new()
        foreach ($comment in $tokens | Where-Object { $_.Kind -eq 'Comment' })
        {
            $match = [regex]::Match($comment.Text, $script:WaiverPattern)
            if (-not $match.Success)
            {
                continue
            }
            $line = $comment.Extent.StartLineNumber
            $kind = $match.Groups['kind'].Value
            if (-not $match.Groups['reason'].Success)
            {
                "${file}:${line}: the waiver has no reason. Write: # test-graph: $kind - <reason>"
                continue
            }
            $matching = @($names | Where-Object { $kind -eq 'allow-file' -or $_.Line -in $line, ($line + 1) })
            if ($matching.Count -eq 0)
            {
                "${file}:${line}: the waiver matches no string any more. Remove it."
            }
            foreach ($name in $matching)
            {
                $null = $waived.Add($name)
            }
        }
        $names | Where-Object { -not $_.IsChance -and -not $waived.Contains($_) } | ForEach-Object { "${file}:$($_.Line): $($_.Name) is out of sight of the test graph. Name the file in Import-ScriptModule or Join-Path, or give the reason: # test-graph: allow-data - <reason>" }
    }

    return [string[]]@($problems)
}

Export-ModuleMember -Function Get-LocalCheckScriptGraph, Get-LocalCheckDependent, Get-LocalCheckUsedFile,
Get-LocalCheckTestFolder, Find-LocalCheckHiddenName, Get-LocalCheckGraphProblem
