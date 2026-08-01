[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string]$ModelKey,
    [string]$BenchmarkPath = (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'benchmarks\model-evaluation.json'),
    [ValidateRange(2048,262144)] [int]$ContextLength = 16384,
    [ValidateRange(30,3600)] [int]$TtlSeconds = 180,
    [string]$OutputPath
)

$ErrorActionPreference = 'Stop'
$lms = Get-Command lms -ErrorAction Stop | Select-Object -First 1
$benchmark = Get-Content -LiteralPath $BenchmarkPath -Raw -Encoding utf8 | ConvertFrom-Json
$identifier = 'hermes-benchmark'
$loaded = $false

try {
    $savedPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $loadOutput = & $lms.Source load $ModelKey --identifier $identifier --context-length $ContextLength --parallel 1 --ttl $TtlSeconds --yes 2>&1
        $loadExitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $savedPreference
    }
    if ($loadExitCode -ne 0) { throw "Model load failed: $($loadOutput -join ' ')" }
    $loaded = $true

    $body = [ordered]@{
        model = $identifier
        temperature = 0
        max_tokens = [int]$benchmark.acceptance.maximumOutputTokens
        messages = @(
            [ordered]@{ role='system'; content=[string]$benchmark.prompt.system },
            [ordered]@{ role='user'; content=[string]$benchmark.prompt.user }
        )
    } | ConvertTo-Json -Depth 7

    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $response = Invoke-RestMethod -Method Post -Uri 'http://127.0.0.1:1234/v1/chat/completions' -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 180
    $watch.Stop()
    $content = [string]$response.choices[0].message.content
    $clean = $content -replace '^\s*```(?:json)?\s*','' -replace '\s*```\s*$',''
    $parsed = $null
    $parseError = $null
    try { $parsed = $clean | ConvertFrom-Json } catch { $parseError = $_.Exception.Message }
    $alpha = @($parsed.projects | Where-Object { $_.name -eq 'Alpha' }) | Select-Object -First 1
    $beta = @($parsed.projects | Where-Object { $_.name -eq 'Beta' }) | Select-Object -First 1

    $result = [ordered]@{
        testedAt = (Get-Date).ToUniversalTime().ToString('o')
        modelKey = $ModelKey
        identifier = $identifier
        contextLength = $ContextLength
        elapsedSeconds = [math]::Round($watch.Elapsed.TotalSeconds, 2)
        usage = $response.usage
        checks = [ordered]@{
            validJson = $null -ne $parsed
            alphaUnknown = $alpha.normalizedStatus -eq 'unknown'
            alphaSourcePreserved = $alpha.sourceStatus -eq 'unconfigured'
            betaBlocked = $beta.normalizedStatus -eq 'blocked'
            uncertaintyPresent = @($parsed.uncertainties).Count -gt 0
        }
        rawContent = $content
        parseError = $parseError
    }
    $result['passed'] = @($result.checks.Values | Where-Object { -not $_ }).Count -eq 0
    $json = $result | ConvertTo-Json -Depth 9
    if ($OutputPath) {
        $parent = Split-Path -Parent $OutputPath
        if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        $json | Set-Content -LiteralPath $OutputPath -Encoding utf8
        Write-Host "Benchmark written to $OutputPath"
    } else {
        $json
    }
} finally {
    if ($loaded) {
        $savedPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try { & $lms.Source unload $identifier 2>&1 | Out-Null } finally { $ErrorActionPreference = $savedPreference }
    }
}
