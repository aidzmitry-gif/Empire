[CmdletBinding()]
param(
    [string]$SourcePath,
    [string]$OwnerTrackPath,
    [string]$CounterpartyTrackPath,
    [string]$OutputPath,
    [string]$Language = 'auto',
    [string]$Model = 'small',
    [string]$Device = 'cpu',
    [string]$ComputeType = 'int8',
    [string]$ErpPython = 'D:\6 Проекты\CRM ERP\voice-consultant\.venv\Scripts\python.exe',
    [switch]$RecordingRightsConfirmed
)

$ErrorActionPreference = 'Stop'
if (-not $RecordingRightsConfirmed) { throw 'RecordingRightsConfirmed is required before transcription.' }
if (-not (Test-Path -LiteralPath $ErpPython -PathType Leaf)) { throw "ERP Python runtime not found: $ErpPython" }

$singleTrack = -not [string]::IsNullOrWhiteSpace($SourcePath)
$twoTracks = -not [string]::IsNullOrWhiteSpace($OwnerTrackPath) -and -not [string]::IsNullOrWhiteSpace($CounterpartyTrackPath)
if ($singleTrack -eq $twoTracks) { throw 'Provide SourcePath or both OwnerTrackPath and CounterpartyTrackPath.' }

$transcriber = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'scripts\conversation\transcribe_with_erp.py'
$arguments = @($transcriber, '--language', $Language, '--model', $Model, '--device', $Device, '--compute-type', $ComputeType)
if ($singleTrack) {
    $arguments += @('--source', (Resolve-Path -LiteralPath $SourcePath).Path)
} else {
    $arguments += @('--owner-track', (Resolve-Path -LiteralPath $OwnerTrackPath).Path)
    $arguments += @('--counterparty-track', (Resolve-Path -LiteralPath $CounterpartyTrackPath).Path)
}
if (-not [string]::IsNullOrWhiteSpace($OutputPath)) { $arguments += @('--output', $OutputPath) }

& $ErpPython @arguments
if ($LASTEXITCODE -ne 0) { throw "ERP transcription failed with exit code $LASTEXITCODE." }
