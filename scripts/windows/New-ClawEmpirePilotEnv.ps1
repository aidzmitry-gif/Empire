[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string]$DestinationPath,
    [string]$TemplatePath,
    [string]$InitialHost = '127.0.0.1',
    [ValidateRange(1,65535)] [int]$Port = 8790,
    [string]$DatabasePath = 'C:/AI/data/claw-empire/claw-empire.sqlite',
    [string]$LogsDirectory = 'C:/AI/logs/claw-empire'
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if ([string]::IsNullOrWhiteSpace($TemplatePath)) { $TemplatePath = Join-Path $projectRoot 'config\claw-empire.env.example' }
if (-not (Test-Path -LiteralPath $TemplatePath -PathType Leaf)) { throw "Template not found: $TemplatePath" }
if (Test-Path -LiteralPath $DestinationPath) { throw "Refusing to overwrite existing environment file: $DestinationPath" }
if ($InitialHost -in @('0.0.0.0', '::', '*')) { throw 'Use a concrete loopback or LAN address, not a wildcard bind.' }

function New-RandomHex {
    $bytes = New-Object byte[] 32
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
    return ([BitConverter]::ToString($bytes)).Replace('-', '').ToLowerInvariant()
}

$values = [ordered]@{
    OAUTH_ENCRYPTION_SECRET = New-RandomHex
    SESSION_SECRET = New-RandomHex
    API_AUTH_TOKEN = New-RandomHex
    INBOX_WEBHOOK_SECRET = New-RandomHex
}
if (@($values.Values | Select-Object -Unique).Count -ne $values.Count) { throw 'Random secret generation produced duplicate values.' }

$text = Get-Content -LiteralPath $TemplatePath -Raw
foreach ($entry in $values.GetEnumerator()) {
    $pattern = "(?m)^$([regex]::Escape($entry.Key))=.*$"
    if ($text -notmatch $pattern) { throw "Template is missing $($entry.Key)." }
    $text = [regex]::Replace($text, $pattern, "$($entry.Key)=$($entry.Value)")
}

$origin = "http://${InitialHost}:$Port"
$replacements = [ordered]@{
    PORT = [string]$Port
    HOST = $InitialHost
    OAUTH_BASE_URL = $origin
    ALLOWED_ORIGINS = $origin
    DB_PATH = $DatabasePath
    LOGS_DIR = $LogsDirectory
}
foreach ($entry in $replacements.GetEnumerator()) {
    $pattern = "(?m)^$([regex]::Escape($entry.Key))=.*$"
    if ($text -notmatch $pattern) { throw "Template is missing $($entry.Key)." }
    $text = [regex]::Replace($text, $pattern, "$($entry.Key)=$($entry.Value)")
}

$parent = Split-Path -Parent $DestinationPath
if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
$text | Set-Content -LiteralPath $DestinationPath -Encoding utf8 -NoNewline
Write-Host "Claw-Empire environment created: $DestinationPath"
Write-Host 'Secrets were generated locally and were not printed.'
