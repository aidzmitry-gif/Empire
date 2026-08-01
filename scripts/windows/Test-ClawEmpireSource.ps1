[CmdletBinding()]
param(
    [string]$RepoPath,
    [string]$LockPath,
    [string]$OutputPath
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if ([string]::IsNullOrWhiteSpace($RepoPath)) { $RepoPath = Join-Path $projectRoot 'vendor\claw-empire' }
if ([string]::IsNullOrWhiteSpace($LockPath)) { $LockPath = Join-Path $projectRoot 'audits\claw-empire-source-lock.json' }

if (-not (Test-Path -LiteralPath $RepoPath -PathType Container)) { throw "Claw-Empire repository not found: $RepoPath" }
if (-not (Test-Path -LiteralPath $LockPath -PathType Leaf)) { throw "Source lock not found: $LockPath" }

$lock = Get-Content -LiteralPath $LockPath -Raw | ConvertFrom-Json
function Invoke-GitReadOnly {
    param([string]$WorkingDirectory, [string[]]$Arguments)
    $value = & git -C $WorkingDirectory @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw "git $($Arguments -join ' ') failed in $WorkingDirectory`: $value" }
    return ($value | Out-String).Trim()
}

$checks = [Collections.Generic.List[object]]::new()
function Add-Check {
    param([string]$Name, [string]$Expected, [string]$Actual)
    $checks.Add([ordered]@{
        name = $Name
        expected = $Expected
        actual = $Actual
        passed = [string]::Equals($Expected, $Actual, [StringComparison]::OrdinalIgnoreCase)
    })
}

Add-Check 'commit' ([string]$lock.commit) (Invoke-GitReadOnly $RepoPath @('rev-parse', 'HEAD'))
Add-Check 'tag' ([string]$lock.tag) (Invoke-GitReadOnly $RepoPath @('describe', '--tags', '--exact-match', 'HEAD'))

foreach ($property in $lock.sha256.PSObject.Properties) {
    $filePath = Join-Path $RepoPath $property.Name
    $actual = if (Test-Path -LiteralPath $filePath -PathType Leaf) {
        (Get-FileHash -LiteralPath $filePath -Algorithm SHA256).Hash
    } else { '<missing>' }
    Add-Check "sha256:$($property.Name)" ([string]$property.Value) $actual
}

foreach ($property in $lock.submodules.PSObject.Properties) {
    $submodulePath = Join-Path $RepoPath $property.Name
    $actual = if (Test-Path -LiteralPath $submodulePath -PathType Container) {
        Invoke-GitReadOnly $submodulePath @('rev-parse', 'HEAD')
    } else { '<missing>' }
    Add-Check "submodule:$($property.Name)" ([string]$property.Value) $actual
}

$failed = @($checks | Where-Object { -not $_.passed })
$result = [ordered]@{
    checkedAt = (Get-Date).ToUniversalTime().ToString('o')
    repositoryPath = (Resolve-Path -LiteralPath $RepoPath).Path
    lockPath = (Resolve-Path -LiteralPath $LockPath).Path
    valid = $failed.Count -eq 0
    checks = $checks
}
$json = $result | ConvertTo-Json -Depth 6

if ($OutputPath) {
    $parent = Split-Path -Parent $OutputPath
    if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $json | Set-Content -LiteralPath $OutputPath -Encoding utf8
    Write-Host "Claw-Empire source report written to $OutputPath"
} else {
    $json
}

if ($failed.Count -gt 0) { exit 2 }
