[CmdletBinding()]
param(
    [string]$ConfigPath = (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'config\endpoints.example.json'),
    [ValidateRange(250,10000)] [int]$TimeoutMilliseconds = 2000,
    [string]$OutputPath
)

$ErrorActionPreference = 'Stop'
$config = Get-Content -LiteralPath $ConfigPath -Raw -Encoding utf8 | ConvertFrom-Json
$results = @()

foreach ($endpoint in $config.endpoints) {
    $placeholder = [string]$endpoint.host -match '^REPLACE_'
    $reachable = $false
    $errorText = $null
    $elapsed = $null
    if (-not $placeholder) {
        $client = [System.Net.Sockets.TcpClient]::new()
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        try {
            $async = $client.BeginConnect([string]$endpoint.host, [int]$endpoint.port, $null, $null)
            if ($async.AsyncWaitHandle.WaitOne($TimeoutMilliseconds)) {
                $client.EndConnect($async)
                $reachable = $client.Connected
            } else {
                $errorText = "timeout after $TimeoutMilliseconds ms"
            }
        } catch {
            $errorText = $_.Exception.Message
        } finally {
            $watch.Stop()
            $elapsed = $watch.ElapsedMilliseconds
            $client.Dispose()
        }
    }
    $results += [ordered]@{
        id = $endpoint.id
        node = $endpoint.node
        host = $endpoint.host
        port = $endpoint.port
        status = if ($placeholder) { 'not-configured' } elseif ($reachable) { 'reachable' } else { 'unreachable' }
        elapsedMilliseconds = $elapsed
        error = $errorText
    }
}

$result = [ordered]@{
    checkedAt = (Get-Date).ToUniversalTime().ToString('o')
    mode = $config.mode
    configured = @($results | Where-Object status -ne 'not-configured').Count
    reachable = @($results | Where-Object status -eq 'reachable').Count
    endpoints = $results
}
$json = $result | ConvertTo-Json -Depth 7
if ($OutputPath) {
    $parent = Split-Path -Parent $OutputPath
    if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $json | Set-Content -LiteralPath $OutputPath -Encoding utf8
    Write-Host "Network report written to $OutputPath"
} else {
    $json
}
