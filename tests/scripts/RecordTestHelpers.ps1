# A repository with a record of its checked files, for the tests of the local check. Dot-source it after TestHelpers.ps1.

function script:New-RecordedRepository
{
    <#
    .SYNOPSIS
    A repository whose record holds the hash of each given file, and files that the record does not name.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([hashtable]$File, [hashtable]$OtherFile = @{})

    $lines = foreach ($path in $File.Keys | Sort-Object)
    {
        $content = [System.Text.Encoding]::UTF8.GetBytes(($File[$path] -join "`n") + "`n")
        $hash = [System.Convert]::ToHexStringLower([System.Security.Cryptography.SHA256]::HashData($content))
        "$hash  $path"
    }
    $files = $File + $OtherFile + @{ 'scripts/checked-files.sha256' = $lines }

    return New-Repository 'recorded' $files
}
