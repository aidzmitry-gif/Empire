[CmdletBinding()]
param(
    [string]$BaseUrl = 'http://127.0.0.1:8790',
    [string]$ApiToken,
    [ValidateRange(2,60)] [int]$TimeoutSeconds = 8,
    [string]$OutputPath
)

$ErrorActionPreference = 'Stop'
$base = $BaseUrl.TrimEnd('/')
$headers = @{}
if (-not [string]::IsNullOrWhiteSpace($ApiToken)) {
    $headers.Authorization = "Bearer $ApiToken"
}

function Invoke-Probe {
    param([string]$Name, [string]$Path, [bool]$RequiresAuth)
    if ($RequiresAuth -and [string]::IsNullOrWhiteSpace($ApiToken)) {
        return [ordered]@{ name=$Name; path=$Path; status='skipped-no-token'; httpStatus=$null; elapsedMilliseconds=$null; data=$null; error=$null }
    }
    $watch = [Diagnostics.Stopwatch]::StartNew()
    try {
        $response = Invoke-RestMethod -Method Get -Uri "$base$Path" -Headers $headers -TimeoutSec $TimeoutSeconds
        $watch.Stop()
        return [ordered]@{ name=$Name; path=$Path; status='ok'; httpStatus=200; elapsedMilliseconds=$watch.ElapsedMilliseconds; data=$response; error=$null }
    } catch {
        $watch.Stop()
        $statusCode = $null
        if ($_.Exception.Response -and $_.Exception.Response.StatusCode) { $statusCode = [int]$_.Exception.Response.StatusCode }
        return [ordered]@{ name=$Name; path=$Path; status='failed'; httpStatus=$statusCode; elapsedMilliseconds=$watch.ElapsedMilliseconds; data=$null; error=$_.Exception.Message }
    }
}

$probes = @(
    Invoke-Probe 'health' '/healthz' $false
    Invoke-Probe 'session' '/api/auth/session' $true
    Invoke-Probe 'agents' '/api/agents' $true
    Invoke-Probe 'active-agents' '/api/agents/active' $true
    Invoke-Probe 'tasks' '/api/tasks' $true
    Invoke-Probe 'cli-status' '/api/cli-status' $true
)

$health = $probes | Where-Object name -eq 'health' | Select-Object -First 1
$agents = $probes | Where-Object name -eq 'agents' | Select-Object -First 1
$active = $probes | Where-Object name -eq 'active-agents' | Select-Object -First 1
$tasks = $probes | Where-Object name -eq 'tasks' | Select-Object -First 1
$result = [ordered]@{
    checkedAt = (Get-Date).ToUniversalTime().ToString('o')
    baseUrl = $base
    tokenProvided = -not [string]::IsNullOrWhiteSpace($ApiToken)
    healthy = $health.status -eq 'ok'
    authenticatedProbesPassed = if ([string]::IsNullOrWhiteSpace($ApiToken)) { $false } else { @($probes | Where-Object { $_.path -like '/api/*' -and $_.status -ne 'ok' }).Count -eq 0 }
    counts = [ordered]@{
        agents = if ($agents.status -eq 'ok') { @($agents.data.agents).Count } else { $null }
        activeAgents = if ($active.status -eq 'ok') { @($active.data.agents).Count } else { $null }
        tasks = if ($tasks.status -eq 'ok') { @($tasks.data.tasks).Count } else { $null }
    }
    probes = $probes
}

# Never serialize the token or authorization header.
$json = $result | ConvertTo-Json -Depth 9
if ($OutputPath) {
    $parent = Split-Path -Parent $OutputPath
    if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $json | Set-Content -LiteralPath $OutputPath -Encoding utf8
    Write-Host "Claw-Empire API report written to $OutputPath"
} else {
    $json
}

if (-not $result.healthy) { exit 2 }
