[CmdletBinding()]
param(
    [int]$RequiredFreeGiB = 200,
    [string]$OutputPath
)

$ErrorActionPreference = 'Stop'
$checks = [System.Collections.Generic.List[object]]::new()

function Add-Check {
    param([string]$Name, [bool]$Passed, [string]$Actual, [bool]$Required = $true)
    $checks.Add([ordered]@{ name=$Name; passed=$Passed; required=$Required; actual=$Actual })
}

function Get-VersionText {
    param([string]$Command, [string[]]$Arguments)
    $cmd = Get-Command $Command -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $cmd) { return $null }
    try { return ((& $cmd.Source @Arguments 2>&1 | Select-Object -First 1) -as [string]).Trim() } catch { return $null }
}

function Get-SafeValue {
    param([scriptblock]$Action)
    try { & $Action } catch { $null }
}

$os = Get-SafeValue { Get-CimInstance Win32_OperatingSystem -ErrorAction Stop }
$computer = Get-SafeValue { Get-CimInstance Win32_ComputerSystem -ErrorAction Stop }
$systemDisk = Get-SafeValue { Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'" -ErrorAction Stop }
if (-not $systemDisk) {
    $psDrive = Get-PSDrive -Name C -ErrorAction SilentlyContinue
    if ($psDrive) {
        $systemDisk = [pscustomobject]@{
            FreeSpace = $psDrive.Free
            Size = $psDrive.Used + $psDrive.Free
        }
    }
}
$physical = @(Get-SafeValue { Get-PhysicalDisk -ErrorAction Stop } | Where-Object { $null -ne $_ })
$activeEthernet = @(Get-SafeValue { Get-NetAdapter -ErrorAction Stop } | Where-Object { $null -ne $_ -and $_.Status -eq 'Up' -and $_.InterfaceDescription -notmatch 'Wi-Fi|Wireless|Bluetooth|VPN|WireGuard|Tailscale' })

$windowsDetected = [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT
Add-Check 'Windows detected' $windowsDetected $(if ($os) { $os.Caption } else { [Environment]::OSVersion.VersionString })
$memoryGiB = if ($computer -and $computer.TotalPhysicalMemory) { $computer.TotalPhysicalMemory / 1GB } else { $null }
Add-Check 'Memory at least 120 GiB visible' (($null -ne $memoryGiB) -and ($memoryGiB -ge 120)) $(if ($null -ne $memoryGiB) { "{0:N1} GiB" -f $memoryGiB } else { 'unavailable; run PowerShell as Administrator' })
$freeGiB = if ($systemDisk -and $null -ne $systemDisk.FreeSpace) { $systemDisk.FreeSpace / 1GB } else { $null }
Add-Check 'C: free space' (($null -ne $freeGiB) -and ($freeGiB -ge $RequiredFreeGiB)) $(if ($null -ne $freeGiB) { "{0:N1} GiB free" -f $freeGiB } else { 'unavailable' })
Add-Check 'Physical disk healthy' (($physical.Count -gt 0) -and (@($physical | Where-Object HealthStatus -ne 'Healthy').Count -eq 0)) $(if ($physical.Count) { ($physical | ForEach-Object { "$($_.FriendlyName):$($_.HealthStatus)" }) -join '; ' } else { 'unavailable; run PowerShell as Administrator' })
Add-Check 'Wired network active' ($activeEthernet.Count -gt 0) (($activeEthernet | ForEach-Object { "$($_.Name) $($_.LinkSpeed)" }) -join '; ')

$nodeVersion = Get-VersionText 'node' @('--version')
$nodeMajor = if ($nodeVersion -match 'v?(\d+)') { [int]$Matches[1] } else { 0 }
Add-Check 'Node.js 20+' ($nodeMajor -ge 20) $(if ($nodeVersion) { $nodeVersion } else { 'not found' })

$pnpmVersion = Get-VersionText 'pnpm' @('--version')
$pnpmOk = if ($pnpmVersion -match '^(\d+)\.(\d+)') { ([int]$Matches[1] -gt 9) -or (([int]$Matches[1] -eq 9) -and ([int]$Matches[2] -ge 15)) } else { $false }
Add-Check 'pnpm 9.15+' $pnpmOk $(if ($pnpmVersion) { $pnpmVersion } else { 'not found' })
Add-Check 'Git available' ($null -ne (Get-Command git -ErrorAction SilentlyContinue)) $(if (Get-Command git -ErrorAction SilentlyContinue) { Get-VersionText 'git' @('--version') } else { 'not found' })
Add-Check 'Python or uv available' (($null -ne (Get-Command python -ErrorAction SilentlyContinue)) -or ($null -ne (Get-Command uv -ErrorAction SilentlyContinue))) 'needed for Graphify'
Add-Check 'Graphify available' (($null -ne (Get-Command graphify -ErrorAction SilentlyContinue)) -or ($null -ne (Get-Command uv -ErrorAction SilentlyContinue))) 'direct command or uv tool' $false

$requiredFailures = @($checks | Where-Object { $_.required -and -not $_.passed })
$result = [ordered]@{
    checkedAt = (Get-Date).ToUniversalTime().ToString('o')
    computerName = $env:COMPUTERNAME
    ready = ($requiredFailures.Count -eq 0)
    checks = $checks
    nextAction = if ($requiredFailures.Count -eq 0) { 'Review OS choice and proceed to controlled Paperclip installation.' } else { 'Resolve required failures before installing Paperclip.' }
}

$json = $result | ConvertTo-Json -Depth 8
if ($OutputPath) {
    $parent = Split-Path -Parent $OutputPath
    if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $json | Set-Content -LiteralPath $OutputPath -Encoding utf8
    Write-Host "Readiness report written to $OutputPath"
} else {
    $json
}

if ($requiredFailures.Count -gt 0) { exit 2 }
