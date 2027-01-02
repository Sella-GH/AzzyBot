# The SARIF filter of the CodeQL analysis: it reads a filter file, such as .github/codeql/sarif-filter.txt, in the syntax of filter-sarif and removes the listed results, for the workflow and for the local step.
# docs/500-operations/060-codeql.md describes the step that uses it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PathGlob.psm1')

function Get-JsonProperty
{
    <#
    .SYNOPSIS
    A property of a parsed JSON object, or null when the object or the property is absent (a plain access fails under strict mode).
    #>
    [OutputType([object])]
    [CmdletBinding()]
    param(
        [AllowNull()]
        [object]$Object,

        [Parameter(Mandatory)]
        [string]$Name
    )

    if ($null -eq $Object)
    {
        return $null
    }
    $property = $Object.PSObject.Properties[$Name]
    if ($property) { $property.Value } else { $null }
}

function Read-SarifFilter
{
    <#
    .SYNOPSIS
    Reads the entries of the SARIF filter, in the syntax of advanced-security/filter-sarif, with the count of results that an entry may carry.
    .DESCRIPTION
    A line is [+|-]<file glob>[:<rule glob>], optionally followed by a space and =<count>, and blank lines and lines that start with # are left out.
    The step "Filter the results" of codeql-analysis.yml reads the file with this function too.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line, Text, Include, File and Rule, the matchers of the two globs, and Count, or $null without one.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $entries = [System.Collections.Generic.List[object]]::new()
    $number = 0
    foreach ($line in Get-Content -LiteralPath $Path)
    {
        $number++
        if ($line -match '^\s*(#|$)')
        {
            continue
        }
        if ($line -notmatch '^(?<sign>[+-]?)(?<pattern>[^\s:]+(?::[^\s:]+)?)(?:\s+=(?<count>[0-9]+))?\z')
        {
            throw "${Path}:${number}: '$line' is no filter line: [+|-]<file glob>[:<rule glob>], optionally followed by =<count>."
        }
        $include = $Matches.sign -ne '-'
        $count = if ($Matches.ContainsKey('count')) { [int]$Matches.count } else { $null }
        if ($include -and $null -ne $count)
        {
            throw "${Path}:${number}: a count belongs to an entry that removes results, not to one that keeps them."
        }
        $file, $rule = $Matches.pattern.Split(':', 2)
        $entries.Add([pscustomobject]@{
                Line = $number
                Text = "$($Matches.sign)$($Matches.pattern)"
                Include = $include
                File = [regex[]]@(New-PathGlobMatcher -Globs $file -DotSegment)
                Rule = [regex[]]@(New-PathGlobMatcher -Globs $(if ($rule) { $rule } else { '**' }) -DotSegment)
                Count = $count
            })
    }
    return $entries.ToArray()
}

function Get-SarifFilterEntry
{
    <#
    .SYNOPSIS
    The entry of the filter that decides a location of a rule, the last one that matches like in filter-sarif, or null when none matches and the location stays.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, the entry of Read-SarifFilter with Line, Text, Include, File, Rule and Count.
    #>
    [OutputType([object])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Filter,

        [Parameter(Mandatory)]
        [string]$Uri,

        [Parameter(Mandatory)]
        [string]$Rule
    )

    $path = $Uri.Replace('\', '/')
    $decision = $null
    foreach ($entry in $Filter)
    {
        if ((Test-PathGlob -Matcher $entry.Rule -Path $Rule) -and (Test-PathGlob -Matcher $entry.File -Path $path))
        {
            $decision = $entry
        }
    }
    return $decision
}

function Update-SarifResult
{
    <#
    .SYNOPSIS
    Reads a SARIF file, removes the locations that the filter removes like the codeql workflow does, writes the file back and returns the remaining and the removed results.
    .DESCRIPTION
    A result stays while one of its locations stays, and a location without a file always stays, as in filter-sarif.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Kept, each with Rule, Level, Location and Message, and Removed, each with Entry, the entry of the filter that removed it, Rule and Location.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Filter
    )

    $sarif = Get-Content -Raw -LiteralPath $Path | ConvertFrom-Json -Depth 100
    $kept = [System.Collections.Generic.List[object]]::new()
    $removed = [System.Collections.Generic.List[object]]::new()
    foreach ($run in $sarif.runs)
    {
        $rules = @(Get-JsonProperty $run.tool.driver 'rules')
        $extensions = @(Get-JsonProperty $run.tool 'extensions')
        $runKept = [System.Collections.Generic.List[object]]::new()
        foreach ($result in @($run.results))
        {
            $locations = @(Get-JsonProperty $result 'locations' | Where-Object { $null -ne $_ })
            $keptLocations = [System.Collections.Generic.List[object]]::new()
            foreach ($location in $locations)
            {
                $artifact = Get-JsonProperty (Get-JsonProperty $location 'physicalLocation') 'artifactLocation'
                $uri = [string](Get-JsonProperty $artifact 'uri')
                $entry = if ($uri) { Get-SarifFilterEntry -Filter $Filter -Uri $uri -Rule ([string]$result.ruleId) }
                else { $null }
                if ($null -eq $entry -or $entry.Include)
                {
                    $keptLocations.Add($location)
                    continue
                }
                $line = Get-JsonProperty (Get-JsonProperty $location.physicalLocation 'region') 'startLine'
                $removed.Add([pscustomobject]@{ Entry = $entry; Rule = [string]$result.ruleId; Location = "${uri}:$line" })
            }
            if ($locations.Count -gt 0 -and $keptLocations.Count -eq 0)
            {
                continue
            }
            if ($locations.Count -gt 0)
            {
                $result.locations = $keptLocations.ToArray()
            }
            $runKept.Add($result)
            $level = Get-JsonProperty $result 'level'
            if (-not $level)
            {
                $reference = Get-JsonProperty $result 'rule'
                $component = Get-JsonProperty $reference 'toolComponent'
                $ruleIndex = Get-JsonProperty $result 'ruleIndex'
                $rule = $null
                if ($null -ne $component)
                {
                    $rule = @(Get-JsonProperty $extensions[$component.index] 'rules')[$reference.index]
                }
                elseif ($null -ne $ruleIndex -and $ruleIndex -ge 0 -and $ruleIndex -lt $rules.Count)
                {
                    $rule = $rules[$ruleIndex]
                }
                $level = Get-JsonProperty (Get-JsonProperty $rule 'defaultConfiguration') 'level'
                if (-not $level)
                {
                    $level = 'warning'
                }
            }
            $physical = Get-JsonProperty $(if ($keptLocations.Count -gt 0) { $keptLocations[0] } else { $null }) 'physicalLocation'
            $uri = [string](Get-JsonProperty (Get-JsonProperty $physical 'artifactLocation') 'uri')
            $line = Get-JsonProperty (Get-JsonProperty $physical 'region') 'startLine'
            $kept.Add([pscustomobject]@{
                    Rule = [string]$result.ruleId
                    Level = $level
                    Location = "${uri}:$line"
                    Message = [string]$result.message.text
                })
        }
        $run.results = $runKept.ToArray()
    }
    $sarif | ConvertTo-Json -Depth 100 -Compress | Set-Content -LiteralPath $Path -Encoding utf8NoBOM
    return [pscustomobject]@{ Kept = $kept.ToArray(); Removed = $removed.ToArray() }
}

function Get-SarifFilterCountProblem
{
    <#
    .SYNOPSIS
    A line for each entry of the filter with a count that removed a different number of results, so that a new result of a listed rule in a listed file does not pass unseen.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Filter,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Removed
    )

    $problems = foreach ($entry in $Filter)
    {
        if ($null -eq $entry.Count)
        {
            continue
        }
        $actual = @($Removed | Where-Object { [object]::ReferenceEquals($_.Entry, $entry) }).Count
        if ($actual -ne $entry.Count)
        {
            "line $($entry.Line) '$($entry.Text)' expects $($entry.Count) result(s) and removed $actual"
        }
    }
    return [string[]]@($problems)
}

Export-ModuleMember -Function Read-SarifFilter, Get-SarifFilterEntry, Update-SarifResult, Get-SarifFilterCountProblem
