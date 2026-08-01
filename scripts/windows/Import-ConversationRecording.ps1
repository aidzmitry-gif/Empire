[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$SourcePath,

    [string]$InboxRoot = (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'data\conversation-inbox'),

    [string]$Title = '',

    [datetime]$RecordedAt = (Get-Date),

    [switch]$RecordingRightsConfirmed
)

$ErrorActionPreference = 'Stop'

if (-not $RecordingRightsConfirmed) {
    throw 'RecordingRightsConfirmed is required before importing a conversation.'
}

$source = Get-Item -LiteralPath $SourcePath -ErrorAction Stop
if ($source.PSIsContainer) { throw 'SourcePath must point to a file.' }

$allowed = @('.mp3', '.wav', '.m4a', '.mp4', '.webm', '.ogg', '.flac', '.txt', '.srt', '.vtt')
$extension = $source.Extension.ToLowerInvariant()
if ($extension -notin $allowed) { throw "Unsupported recording or transcript extension: $extension" }

$hash = (Get-FileHash -LiteralPath $source.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
$recordingId = '{0}-{1}' -f $RecordedAt.ToUniversalTime().ToString('yyyyMMddTHHmmssZ'), $hash.Substring(0, 12)
$targetDirectory = Join-Path $InboxRoot $recordingId
$targetFile = Join-Path $targetDirectory $source.Name
$metadataFile = Join-Path $targetDirectory 'source.json'

New-Item -ItemType Directory -Path $targetDirectory -Force | Out-Null
if (-not (Test-Path -LiteralPath $targetFile)) {
    Copy-Item -LiteralPath $source.FullName -Destination $targetFile
}

$metadata = [ordered]@{
    schemaVersion = 1
    recordingId = $recordingId
    title = $Title
    recordedAt = $RecordedAt.ToUniversalTime().ToString('o')
    importedAt = (Get-Date).ToUniversalTime().ToString('o')
    sourceFileName = $source.Name
    storedPath = $targetFile
    sourceSha256 = $hash
    sizeBytes = $source.Length
    recordingRightsConfirmed = $true
    status = 'queued-for-local-transcription'
}

$metadata | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $metadataFile -Encoding UTF8
$metadata | ConvertTo-Json -Depth 4
