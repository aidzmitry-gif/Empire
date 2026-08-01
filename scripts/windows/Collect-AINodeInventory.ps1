[CmdletBinding()]
param(
    [string]$OutputPath
)

$ErrorActionPreference = 'Stop'

function Get-SafeValue {
    param([scriptblock]$Action)
    try { & $Action } catch { $null }
}

$os = Get-SafeValue { Get-CimInstance Win32_OperatingSystem -ErrorAction Stop }
$computer = Get-SafeValue { Get-CimInstance Win32_ComputerSystem -ErrorAction Stop }
$cpu = Get-SafeValue { Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1 }
$disks = @(Get-SafeValue {
    Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction Stop | ForEach-Object {
        [ordered]@{
            name = $_.DeviceID
            sizeGiB = [math]::Round($_.Size / 1GB, 1)
            freeGiB = [math]::Round($_.FreeSpace / 1GB, 1)
            freePercent = if ($_.Size) { [math]::Round(100 * $_.FreeSpace / $_.Size, 1) } else { $null }
        }
    }
})
$physicalDisks = @(Get-SafeValue {
    Get-PhysicalDisk -ErrorAction Stop | ForEach-Object {
        [ordered]@{
            friendlyName = $_.FriendlyName
            mediaType = [string]$_.MediaType
            healthStatus = [string]$_.HealthStatus
            operationalStatus = [string]$_.OperationalStatus
            sizeGiB = [math]::Round($_.Size / 1GB, 1)
        }
    }
})
$adapters = @(Get-SafeValue {
    Get-NetAdapter -ErrorAction Stop | Where-Object Status -eq 'Up' | ForEach-Object {
        [ordered]@{
            name = $_.Name
            description = $_.InterfaceDescription
            linkSpeed = [string]$_.LinkSpeed
        }
    }
}) | Where-Object { $null -ne $_ }
$disks = @($disks | Where-Object { $null -ne $_ })
$physicalDisks = @($physicalDisks | Where-Object { $null -ne $_ })

$result = [ordered]@{
    collectedAt = (Get-Date).ToUniversalTime().ToString('o')
    computerName = $env:COMPUTERNAME
    operatingSystem = if ($os) { "$($os.Caption) $($os.Version)" } else { $null }
    manufacturer = $computer.Manufacturer
    model = $computer.Model
    memoryGiB = if ($computer.TotalPhysicalMemory) { [math]::Round($computer.TotalPhysicalMemory / 1GB, 1) } else { $null }
    processor = $cpu.Name
    logicalDisks = $disks
    physicalDisks = $physicalDisks
    activeNetworkAdapters = $adapters
    permissionsNote = if (-not $os -or -not $computer) { 'Some hardware fields are unavailable. Run PowerShell as Administrator for a complete inventory.' } else { $null }
    tools = [ordered]@{}
}

foreach ($tool in @('git','node','pnpm','python','python3','uv','lms','graphify')) {
    $cmd = Get-Command $tool -ErrorAction SilentlyContinue | Select-Object -First 1
    $result.tools[$tool] = if ($cmd) { $cmd.Source } else { $null }
}

$json = $result | ConvertTo-Json -Depth 8
if ($OutputPath) {
    $parent = Split-Path -Parent $OutputPath
    if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $json | Set-Content -LiteralPath $OutputPath -Encoding utf8
    Write-Host "Inventory written to $OutputPath"
} else {
    $json
}
