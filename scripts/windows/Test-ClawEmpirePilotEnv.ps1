[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string]$Path,
    [switch]$AllowLan
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Environment file not found: $Path" }

$settings = @{}
foreach ($line in Get-Content -LiteralPath $Path) {
    if ($line -match '^\s*#' -or [string]::IsNullOrWhiteSpace($line)) { continue }
    if ($line -notmatch '^([^=]+)=(.*)$') { throw "Invalid environment line: $line" }
    $settings[$matches[1].Trim()] = $matches[2].Trim()
}

$errors = [Collections.Generic.List[string]]::new()
$secretNames = @('OAUTH_ENCRYPTION_SECRET', 'SESSION_SECRET', 'API_AUTH_TOKEN', 'INBOX_WEBHOOK_SECRET')
$secretFingerprints = @()
foreach ($name in $secretNames) {
    $value = [string]$settings[$name]
    if ([string]::IsNullOrWhiteSpace($value) -or $value -match '^__.*__$' -or $value.Length -lt 64) {
        $errors.Add("$name must contain a generated value of at least 64 characters.")
    } else {
        $bytes = [Text.Encoding]::UTF8.GetBytes($value)
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $secretFingerprints += ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '') } finally { $sha.Dispose() }
    }
}
if (@($secretFingerprints | Select-Object -Unique).Count -ne $secretFingerprints.Count) { $errors.Add('All four secrets must be distinct.') }
if ($settings['AUTO_UPDATE_ENABLED'] -ne '0') { $errors.Add('AUTO_UPDATE_ENABLED must be 0 during the pilot.') }
if ($settings['UPDATE_CHECK_ENABLED'] -ne '0') { $errors.Add('UPDATE_CHECK_ENABLED must be 0 during the pilot.') }
if ($settings['HOST'] -in @('0.0.0.0', '::', '*')) { $errors.Add('HOST must not be a wildcard address.') }
if (-not $AllowLan -and $settings['HOST'] -notin @('127.0.0.1', 'localhost', '::1')) { $errors.Add('Initial smoke test must bind to loopback. Use -AllowLan only after it passes.') }
if ([string]::IsNullOrWhiteSpace([string]$settings['ALLOWED_ORIGINS'])) { $errors.Add('ALLOWED_ORIGINS must be explicit.') }

[ordered]@{
    checkedAt = (Get-Date).ToUniversalTime().ToString('o')
    path = (Resolve-Path -LiteralPath $Path).Path
    valid = $errors.Count -eq 0
    mode = if ($AllowLan) { 'lan' } else { 'loopback' }
    host = $settings['HOST']
    port = $settings['PORT']
    secretsPresent = $secretFingerprints.Count
    errors = $errors
} | ConvertTo-Json -Depth 4

if ($errors.Count -gt 0) { exit 2 }
