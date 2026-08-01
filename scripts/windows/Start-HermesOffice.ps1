[CmdletBinding()]
param(
    [string]$ProjectRoot = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)),
    [ValidateRange(1, 65535)] [int]$ApiPort = 8790,
    [ValidateRange(1, 65535)] [int]$WebPort = 8800
)

$ErrorActionPreference = 'Stop'
$clawRoot = Join-Path $ProjectRoot 'vendor\claw-empire'
$envPath = Join-Path $clawRoot '.env'
$codexBin = Join-Path $ProjectRoot 'runtime\codex-cli\node_modules\.bin'
$runtimeRoot = Join-Path $ProjectRoot 'runtime'
$logRoot = Join-Path $runtimeRoot 'logs\claw-empire'
$pidPath = Join-Path $runtimeRoot 'claw-empire.pid'

if (-not (Test-Path -LiteralPath $envPath -PathType Leaf)) { throw "Claw-Empire environment is missing: $envPath" }
if (-not (Test-Path -LiteralPath (Join-Path $codexBin 'codex.cmd') -PathType Leaf)) { throw "Local Codex CLI is missing: $codexBin" }
if (-not (Test-Path -LiteralPath (Join-Path $clawRoot 'node_modules') -PathType Container)) { throw 'Claw-Empire dependencies are missing.' }

try {
    $health = Invoke-WebRequest -UseBasicParsing -Uri "http://127.0.0.1:$ApiPort/healthz" -TimeoutSec 2
    if ($health.StatusCode -eq 200) { throw "Hermes office is already running on port $ApiPort." }
} catch {
    if ($_.Exception.Message -like 'Hermes office is already running*') { throw }
}

New-Item -ItemType Directory -Path $logRoot -Force | Out-Null
$variables = [Environment]::GetEnvironmentVariables()
$pathParts = @([string]$variables['Path'], [string]$variables['PATH']) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
$normalizedPath = (@($codexBin) + $pathParts) -join ';'
[Environment]::SetEnvironmentVariable('PATH', $null, 'Process')
[Environment]::SetEnvironmentVariable('Path', $normalizedPath, 'Process')

$stdout = Join-Path $logRoot 'dev.stdout.log'
$stderr = Join-Path $logRoot 'dev.stderr.log'
$npm = 'C:\Program Files\nodejs\npm.cmd'
$process = Start-Process -FilePath $npm -ArgumentList @('run', 'dev:local') -WorkingDirectory $clawRoot -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr -PassThru
Set-Content -LiteralPath $pidPath -Value $process.Id -Encoding ascii

$api = $null
for ($attempt = 0; $attempt -lt 20; $attempt++) {
    try {
        $api = Invoke-WebRequest -UseBasicParsing -Uri "http://127.0.0.1:$ApiPort/healthz" -TimeoutSec 2
        break
    } catch {
        Start-Sleep -Seconds 1
    }
}
if (-not $api) { throw "Hermes office did not become healthy. Check $stdout and $stderr" }

[ordered]@{
    running = $true
    pid = $process.Id
    api = "http://127.0.0.1:$ApiPort"
    ui = "http://127.0.0.1:$WebPort"
    codexCli = (Join-Path $codexBin 'codex.cmd')
    paidApiProviders = 0
} | ConvertTo-Json
