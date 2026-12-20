<#
.SYNOPSIS
  One pass of the loop: fetch -> init -> validate -> plan -> apply -> output -> render -> ledger.

.DESCRIPTION
  Stops at the first failure. Nothing downstream of a failed step runs.
  -SkipFetch : do not touch the network; use the registry as pinned.
  -PlanOnly  : stop after plan and show the diff; no apply, no ledger entry.
#>
[CmdletBinding()]
param(
  [switch]$SkipFetch,
  [switch]$PlanOnly
)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$bp   = Join-Path $root 'blueprint'
$docs = Join-Path $root 'docs'
$ledgerDir  = Join-Path $root 'ledger'
$ledgerFile = Join-Path $ledgerDir 'ledger.jsonl'
New-Item -ItemType Directory -Force -Path $docs, $ledgerDir | Out-Null

function Step([string]$n, [string]$msg) { Write-Host ("[build] {0} {1}" -f $n, $msg) -ForegroundColor Cyan }
function Sha256Hex([string]$Path) { (Get-FileHash -Algorithm SHA256 -Path $Path).Hash.ToLowerInvariant() }
function Sha256Text([string]$Text) {
  $sha = [Security.Cryptography.SHA256]::Create()
  ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))) -replace '-', '').ToLowerInvariant()
}

# 1. sources
if ($SkipFetch) { Step '1/7' 'fetch skipped (-SkipFetch)' }
else {
  Step '1/7' 'fetch sources'
  $global:LASTEXITCODE = 0
  & (Join-Path $root 'sources/fetch.ps1')
  if ($LASTEXITCODE -eq 2) { Write-Host '[build] upstream drift detected; registry unchanged. Re-run fetch.ps1 -Repin to accept, or keep the old pin.' -ForegroundColor Yellow }
  elseif ($LASTEXITCODE -ne 0) { throw "fetch failed ($LASTEXITCODE)" }
}

Push-Location $bp
try {
  # 2. init
  Step '2/7' 'terraform init'
  terraform init -input=false -no-color | ForEach-Object { "        $_" }
  if ($LASTEXITCODE -ne 0) { throw 'terraform init failed' }

  # 3. validate
  Step '3/7' 'terraform validate'
  terraform validate -no-color | ForEach-Object { "        $_" }
  if ($LASTEXITCODE -ne 0) { throw 'terraform validate failed' }

  # 4. plan
  Step '4/7' 'terraform plan'
  terraform plan -input=false -no-color '-out=stage.tfplan' | ForEach-Object { "        $_" }
  if ($LASTEXITCODE -ne 0) { throw 'terraform plan refused the architecture (see diagnostics above)' }
  terraform show -json stage.tfplan | Set-Content -Encoding utf8NoBOM stage.tfplan.json
  $planHash = Sha256Hex (Join-Path $bp 'stage.tfplan.json')
  Write-Host "[build]     plan sha256 $($planHash.Substring(0,12))"
  Import-Module (Join-Path $root 'tools/TerraformAgenticBlueprint/TerraformAgenticBlueprint.psd1')
  Get-TabPlanChange -PlanJson (Join-Path $bp 'stage.tfplan.json') | Out-Null
  if ($PlanOnly) { Step 'stop' 'plan only (-PlanOnly); no apply, no ledger entry'; return }

  # 5. apply
  Step '5/7' 'terraform apply'
  terraform apply -input=false -no-color stage.tfplan | ForEach-Object { "        $_" }
  if ($LASTEXITCODE -ne 0) { throw 'terraform apply failed' }

  # 6. output -> docs/architecture.json
  Step '6/7' 'export architecture.json'
  $archJson = terraform output -json architecture
  if ($LASTEXITCODE -ne 0) { throw 'terraform output failed' }
  [IO.File]::WriteAllText((Join-Path $docs 'architecture.json'), ($archJson -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
  $fingerprint = (terraform output -raw input_fingerprint)
  Write-Host "[build]     input fingerprint $($fingerprint.Substring(0,12))"
}
finally { Pop-Location }

# 7. render + ledger
Step '7/7' 'render views'
$global:LASTEXITCODE = 0
& (Join-Path $root 'render/render.ps1')
if ($LASTEXITCODE -ne 0) { throw 'render failed' }

$prev = if (Test-Path $ledgerFile) { $last = Get-Content $ledgerFile | Select-Object -Last 1; if ($last) { Sha256Text $last } else { '' } } else { '' }
$entry = [ordered]@{
  ts                = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
  input_fingerprint = $fingerprint
  plan_sha256       = $planHash
  registry_sha256   = Sha256Hex (Join-Path $root 'sources/registry.json')
  prev_entry_sha256 = $prev
}
$line = ($entry | ConvertTo-Json -Compress)
[IO.File]::AppendAllText($ledgerFile, $line + "`n", [Text.UTF8Encoding]::new($false))
Write-Host "[build] ledger +1 entry (prev $(if ($prev) { $prev.Substring(0,12) } else { 'genesis' }))"
Write-Host "[build] done. open docs/index.html" -ForegroundColor Green
