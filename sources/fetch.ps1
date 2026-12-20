<#
.SYNOPSIS
  Download, hash and pin the sources in sources/registry.json.

.DESCRIPTION
  Default: fetch every entry whose sha256 is empty, store it as sources/raw/<sha256>.<kind>,
  write sha256 + retrieved_at back into the registry.

  -Check : re-download every pinned entry and report drift. Changes nothing.
  -Repin : like -Check, but when content drifted, store the new file and update the registry.
           The old file stays in sources/raw so the ledger can still resolve the old hash.

  Only https URLs on hosts already present in the registry are fetched (up to 3 redirects followed).
#>
[CmdletBinding()]
param(
  [switch]$Check,
  [switch]$Repin
)
$ErrorActionPreference = 'Stop'
$here     = Split-Path -Parent $MyInvocation.MyCommand.Path
$regPath  = Join-Path $here 'registry.json'
$rawDir   = Join-Path $here 'raw'
New-Item -ItemType Directory -Force -Path $rawDir | Out-Null

$registry = Get-Content $regPath -Raw | ConvertFrom-Json
$allowedHosts = $registry.sources | ForEach-Object { ([uri]$_.url).Host } | Sort-Object -Unique
Write-Host "[fetch] registry: $($registry.sources.Count) sources, allowed hosts: $($allowedHosts -join ', ')"

function Get-Sha256Hex([string]$Path) {
  (Get-FileHash -Algorithm SHA256 -Path $Path).Hash.ToLowerInvariant()
}

$changed = 0; $pinned = 0; $drift = 0; $failed = 0
foreach ($s in $registry.sources) {
  $uri = [uri]$s.url
  if ($uri.Scheme -ne 'https' -or $allowedHosts -notcontains $uri.Host) {
    Write-Host "[fetch] $($s.id) REFUSED: $($s.url) is not https on an allowed host" -ForegroundColor Red
    $failed++; continue
  }
  $hasPin = -not [string]::IsNullOrEmpty($s.sha256)
  if ($hasPin -and -not ($Check -or $Repin)) {
    Write-Host "[fetch] $($s.id) pinned $($s.sha256.Substring(0,12)) (skip; use -Check to verify)"
    $pinned++; continue
  }

  $tmp = Join-Path $rawDir ("tmp-" + $s.id + "." + $s.kind)
  Write-Host "[fetch] $($s.id) GET $($s.url)"
  try {
    Invoke-WebRequest -Uri $s.url -OutFile $tmp -MaximumRedirection 3 -UseBasicParsing `
      -UserAgent 'terraform-agentic-blueprint/fetch' | Out-Null
  } catch {
    Write-Host "[fetch] $($s.id) FAILED: $($_.Exception.Message)" -ForegroundColor Red
    $failed++; continue
  }
  $hash  = Get-Sha256Hex $tmp
  $final = Join-Path $rawDir ($hash + "." + $s.kind)
  $size  = (Get-Item $tmp).Length

  if ($hasPin -and $hash -eq $s.sha256) {
    Remove-Item $tmp
    Write-Host "[fetch] $($s.id) OK   $($hash.Substring(0,12)) unchanged ($size bytes)" -ForegroundColor Green
    $pinned++; continue
  }
  if ($hasPin -and $hash -ne $s.sha256) {
    $drift++
    Write-Host "[fetch] $($s.id) DRIFT registry=$($s.sha256.Substring(0,12)) upstream=$($hash.Substring(0,12)) ($size bytes)" -ForegroundColor Yellow
    if (-not $Repin) { Remove-Item $tmp; continue }
  }

  Move-Item -Force $tmp $final
  $s.sha256       = $hash
  $s.retrieved_at = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
  $changed++
  Write-Host "[fetch] $($s.id) PIN  $($hash.Substring(0,12)) -> $(Split-Path -Leaf $final) ($size bytes)" -ForegroundColor Cyan
}

if ($changed -gt 0) {
  # Write with LF endings and 2-space indent so the registry hashes the same on every OS.
  $json = ($registry | ConvertTo-Json -Depth 6).Replace("`r`n", "`n")
  [IO.File]::WriteAllText($regPath, $json + "`n", [Text.UTF8Encoding]::new($false))
  Write-Host "[fetch] registry updated ($changed entries)"
}
Write-Host "[fetch] done: pinned=$pinned changed=$changed drift=$drift failed=$failed"
if ($failed -gt 0) { exit 1 }
if ($drift -gt 0 -and -not $Repin) { exit 2 }
exit 0
