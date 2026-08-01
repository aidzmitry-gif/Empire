[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$required = @(
    'README.md',
    'config\.env.example',
    'config\nodes.example.json',
    'config\endpoints.example.json',
    'config\claw-empire-pilot.example.json',
    'config\conversation-memory.example.json',
    'config\employee-status-map.json',
    'config\claw-empire.env.example',
    'config\model-routing.example.json',
    'agents\coordinator.md',
    'agents\portfolio-analyst.md',
    'agents\quality-reviewer.md',
    'agents\archivist.md',
    'agents\personal-assistant.md',
    'workflows\daily-portfolio-brief.md',
    'workflows\knowledge-maintenance.md',
    'workflows\owner-daily-brief.md',
    'workflows\conversation-memory-ingest.md',
    'workflows\schemas\daily-portfolio-brief.schema.json',
    'workflows\schemas\knowledge-change-proposal.schema.json',
    'workflows\schemas\owner-daily-brief.schema.json',
    'workflows\schemas\conversation-memory-proposal.schema.json',
    'deployment\MINI1_RUNBOOK.md',
    'deployment\CLAW_EMPIRE_RUNBOOK.md',
    'audits\claw-empire-source-lock.json',
    'audits\CLAW_EMPIRE_INSTALL_AUDIT.md',
    'scripts\windows\Collect-AINodeInventory.ps1',
    'scripts\windows\Test-AINodeReadiness.ps1',
    'scripts\windows\New-PortfolioEvidenceSnapshot.ps1',
    'scripts\windows\Invoke-GraphifyQuery.ps1',
    'scripts\windows\Test-AINetwork.ps1',
    'scripts\windows\Test-LMStudioModel.ps1',
    'scripts\windows\Test-ClawEmpireApi.ps1',
    'scripts\windows\Test-ClawEmpireSource.ps1',
    'scripts\windows\Import-ConversationRecording.ps1',
    'scripts\windows\Invoke-ErpConversationTranscription.ps1',
    'scripts\windows\Start-HermesOffice.ps1',
    'scripts\conversation\transcribe_with_erp.py',
    'scripts\windows\New-ClawEmpirePilotEnv.ps1',
    'scripts\windows\Test-ClawEmpirePilotEnv.ps1',
    'benchmarks\model-evaluation.json'
)

$missing = @($required | Where-Object { -not (Test-Path -LiteralPath (Join-Path $root $_)) })
if ($missing.Count) { throw "Missing required files: $($missing -join ', ')" }

$jsonFiles = @(
    'config\nodes.example.json',
    'config\endpoints.example.json',
    'config\claw-empire-pilot.example.json',
    'config\conversation-memory.example.json',
    'config\employee-status-map.json',
    'audits\claw-empire-source-lock.json',
    'config\model-routing.example.json',
    'workflows\schemas\daily-portfolio-brief.schema.json',
    'workflows\schemas\knowledge-change-proposal.schema.json',
    'workflows\schemas\owner-daily-brief.schema.json',
    'workflows\schemas\conversation-memory-proposal.schema.json',
    'benchmarks\model-evaluation.json'
)
foreach ($relative in $jsonFiles) {
    $null = Get-Content -LiteralPath (Join-Path $root $relative) -Raw | ConvertFrom-Json
}

$envText = Get-Content -LiteralPath (Join-Path $root 'config\.env.example') -Raw
if ($envText -match '(?im)^(PAPERCLIP_SESSION_SECRET|LMSTUDIO_API_TOKEN|HERMES_GATEWAY_TOKEN)=.+$') {
    throw 'A secret placeholder contains a value.'
}

$nodes = Get-Content -LiteralPath (Join-Path $root 'config\nodes.example.json') -Raw | ConvertFrom-Json
if (@($nodes.nodes).Count -ne 4) { throw 'Expected exactly four registered devices.' }
if (@($nodes.nodes | Where-Object id -eq 'owner-laptop').alwaysOnServices.Count -ne 0) { throw 'Laptop must not have always-on services.' }

$pilot = Get-Content -LiteralPath (Join-Path $root 'config\claw-empire-pilot.example.json') -Raw | ConvertFrom-Json
$employees = @($pilot.office.employees)
if ($employees.Count -ne 5) { throw 'Expected exactly five pilot employees.' }
if (@($employees | Where-Object id -eq 'portfolio-archivist').Count -ne 1) { throw 'Archivist employee is missing from the pilot office.' }
if (@($employees | Where-Object id -eq 'owner-personal-assistant').Count -ne 1) { throw 'Personal assistant employee is missing from the pilot office.' }
if (-not $pilot.knowledge.writesRequireHumanApproval) { throw 'Knowledge writes must require human approval.' }
if (-not $pilot.ownerInterface.externalActionsRequireOwnerApproval) { throw 'Personal assistant external actions must require owner approval.' }
if ($pilot.execution.paidApiProvidersEnabled) { throw 'Paid API providers must be disabled.' }
if ($pilot.execution.defaultProvider -ne 'codex-cli-chatgpt-subscription') { throw 'The pilot must default to Codex CLI with ChatGPT subscription auth.' }
if (@($employees | Where-Object provider -ne 'codex').Count -ne 0) { throw 'All pilot employees must use Codex CLI.' }

$conversation = Get-Content -LiteralPath (Join-Path $root 'config\conversation-memory.example.json') -Raw | ConvertFrom-Json
if ($conversation.transcription.mode -ne 'local-only') { throw 'Conversation transcription must default to local-only.' }
if ($conversation.transcription.engine -ne 'erp-faster-whisper') { throw 'Conversation transcription must reuse the CRM ERP faster-whisper runtime.' }
if ($conversation.transcription.speakerSeparation.mode -ne 'separate-tracks-preferred') { throw 'Separate owner/counterparty tracks must be preferred.' }
if ($conversation.transcription.speakerSeparation.automaticDiarization -ne 'not-enabled') { throw 'Automatic diarization must not be marked enabled until it is verified.' }
if ($conversation.transcription.cloudFallbackEnabled) { throw 'Conversation cloud transcription fallback must be disabled.' }
if (-not $conversation.projectWrites.requiresOwnerApproval) { throw 'Conversation-derived project writes must require owner approval.' }
if ($conversation.privacy.indexRawTranscriptInGraphify) { throw 'Raw conversation transcripts must not be indexed in Graphify.' }

[ordered]@{
    valid = $true
    filesChecked = $required.Count
    jsonFilesChecked = $jsonFiles.Count
    laptopAlwaysOnServices = 0
    message = 'Implementation kit is structurally valid.'
} | ConvertTo-Json
