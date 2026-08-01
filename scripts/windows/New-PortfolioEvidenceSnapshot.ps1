[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string]$PortfolioRoot,
    [string]$OutputPath
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $PortfolioRoot).Path
$registryPath = Join-Path $root 'portfolio\projects.json'
$graphPath = Join-Path $root 'graphify-out\graph.json'
if (-not (Test-Path -LiteralPath $registryPath)) { throw "Portfolio registry not found: $registryPath" }
if (-not (Test-Path -LiteralPath $graphPath)) { throw "Portfolio graph not found: $graphPath" }

$registry = Get-Content -LiteralPath $registryPath -Raw -Encoding utf8 | ConvertFrom-Json
$graph = Get-Content -LiteralPath $graphPath -Raw -Encoding utf8 | ConvertFrom-Json
$projects = @()
foreach ($property in $registry.projects.PSObject.Properties) {
    $value = $property.Value
    $projects += [ordered]@{
        name = $property.Name
        sourceStatus = $value.status
        normalizedStatus = if ($value.status -in @('active','attention','blocked','paused','completed')) { $value.status } else { 'unknown' }
        priority = $value.priority
        goalConfigured = -not [string]::IsNullOrWhiteSpace([string]$value.goal)
        nextActionConfigured = -not [string]::IsNullOrWhiteSpace([string]$value.nextAction)
        blockerCount = @($value.blockers).Count
        sourceFile = $registryPath
    }
}

$mojibakeCount = @($projects | Where-Object { $_.name -match 'Р[\p{L}]' }).Count
$unconfiguredCount = @($projects | Where-Object sourceStatus -eq 'unconfigured').Count
$graphInfo = Get-Item -LiteralPath $graphPath
$result = [ordered]@{
    collectedAt = (Get-Date).ToUniversalTime().ToString('o')
    mode = 'read-only'
    portfolioRoot = $root
    graph = [ordered]@{
        path = $graphPath
        lastWriteTimeUtc = $graphInfo.LastWriteTimeUtc.ToString('o')
        freshnessKnown = $false
        nodeCount = @($graph.nodes).Count
        linkCount = @($graph.links).Count
    }
    registry = [ordered]@{
        path = $registryPath
        projectCount = $projects.Count
        unconfiguredCount = $unconfiguredCount
        possibleMojibakeNames = $mojibakeCount
    }
    projects = $projects
    warnings = @(
        if ($unconfiguredCount) { "$unconfiguredCount project statuses are unconfigured and must remain unknown." }
        if ($mojibakeCount) { "$mojibakeCount project names may contain encoding damage (mojibake)." }
        'Graph file modification time is recorded but is not proof that project knowledge is current.'
    )
}

$json = $result | ConvertTo-Json -Depth 9
if ($OutputPath) {
    $parent = Split-Path -Parent $OutputPath
    if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $json | Set-Content -LiteralPath $OutputPath -Encoding utf8
    Write-Host "Evidence snapshot written to $OutputPath"
} else {
    $json
}
