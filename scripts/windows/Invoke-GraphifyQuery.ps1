[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string]$GraphRoot,
    [Parameter(Mandatory)] [string]$Question,
    [Parameter(Mandatory)] [string[]]$Terms,
    [ValidateSet('bfs','dfs')] [string]$Mode = 'bfs',
    [ValidateRange(200,10000)] [int]$Budget = 1500
)

$ErrorActionPreference = 'Stop'
$resolvedRoot = (Resolve-Path -LiteralPath $GraphRoot).Path
$graphPath = Join-Path $resolvedRoot 'graphify-out\graph.json'
if (-not (Test-Path -LiteralPath $graphPath)) {
    throw "Existing graph not found: $graphPath"
}

$scriptRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$traversalScript = Join-Path $scriptRoot 'scripts\graphify_traverse.py'
if (-not (Test-Path -LiteralPath $traversalScript)) { throw "Traversal helper not found: $traversalScript" }
$python = Get-Command python -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $python) { $python = Get-Command python3 -ErrorAction SilentlyContinue | Select-Object -First 1 }
if (-not $python) { throw 'Python 3 not found.' }

Write-Verbose "Original question: $Question"
& $python.Source $traversalScript --graph-root $resolvedRoot --terms $Terms --budget $Budget --mode $Mode
if ($LASTEXITCODE -ne 0) { throw "Bounded Graphify traversal failed with exit code $LASTEXITCODE" }
