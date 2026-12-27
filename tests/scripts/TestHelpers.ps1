# What every test file of the scripts loads first, with a dot-source in BeforeAll.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
# A failed git call in the setup of a test ends it
$PSNativeCommandUseErrorActionPreference = $true
