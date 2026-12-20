# TerraformAgenticBlueprint
#
# The tool surface for this repo. Every operation an agent or a human runs
# against the blueprint goes through one of these functions, so "what tools
# exist" is answered by Get-Command -Module TerraformAgenticBlueprint.
#
# Read-only tools:   Get-TabRepoRoot, Test-TabBlueprint, Get-TabPlanChange, Get-TabLedger
# Mutating tools:    Invoke-TabFetch, Invoke-TabBuild, Invoke-TabRender

$script:SafeLabel = "^[A-Za-z0-9 .,:;()'/_-]+$"

function Write-TabStep([string]$Tool, [string]$Message, [string]$Color = 'Gray') {
  Write-Host ('[{0}] {1}' -f $Tool, $Message) -ForegroundColor $Color
}

function Get-TabRepoRoot {
  <#
  .SYNOPSIS  Absolute path of the repo this module lives in.
  #>
  [CmdletBinding()] param()
  (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
}

function Test-TabBlueprint {
  <#
  .SYNOPSIS  Pre-plan lint. Fast checks that do not need Terraform.
  .DESCRIPTION
    Parses every .ps1/.psm1 in the repo with the PowerShell parser, loads every
    architecture plane and the source registry, and checks ids, safe labels,
    citations, mitigations and flows. Terraform enforces the same rules at plan;
    this runs them earlier and prints every failure, not just the first.
    Returns $true when clean.
  #>
  [CmdletBinding()] param()
  $root = Get-TabRepoRoot
  $fail = [System.Collections.Generic.List[string]]::new()

  Write-TabStep 'test' 'parsing PowerShell sources'
  Get-ChildItem $root -Recurse -Include *.ps1, *.psm1 -File | Where-Object FullName -notmatch '\\\.terraform\\' | ForEach-Object {
    $t = $null; $e = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$t, [ref]$e)
    foreach ($x in $e) { $fail.Add(('{0}:{1}:{2} {3}' -f $_.Name, $x.Extent.StartLineNumber, $x.Extent.StartColumnNumber, $x.Message)) }
    Write-TabStep 'test' ('  {0} ({1} errors)' -f $_.Name, @($e).Count)
  }

  Write-TabStep 'test' 'loading sources/registry.json'
  $reg = Get-Content (Join-Path $root 'sources/registry.json') -Raw | ConvertFrom-Json
  $srcIds = @($reg.sources | ForEach-Object id)
  foreach ($s in $reg.sources) {
    if ($s.id -notmatch '^SRC-[0-9]{3}$') { $fail.Add("registry: bad id '$($s.id)'") }
    if ($s.title -notmatch $script:SafeLabel) { $fail.Add("registry $($s.id): unsafe title") }
    if ($s.sha256 -notmatch '^[a-f0-9]{64}$') { $fail.Add("registry $($s.id): not pinned (run Invoke-TabFetch)") }
    elseif (-not (Test-Path (Join-Path $root ('sources/raw/' + $s.sha256 + '.' + $s.kind)))) { $fail.Add("registry $($s.id): pinned file missing from sources/raw") }
  }
  Write-TabStep 'test' ('  {0} sources' -f $srcIds.Count)

  Write-TabStep 'test' 'loading blueprint/architecture-planes'
  $planeFiles = @(Get-ChildItem (Join-Path $root 'blueprint/architecture-planes') -Filter *.json)
  $planes = @{}
  foreach ($f in $planeFiles) {
    $p = Get-Content $f.FullName -Raw | ConvertFrom-Json
    $planes[$p.id] = $p
    if ($p.id -notmatch '^[a-z0-9-]+-plane$') { $fail.Add("$($f.Name): id '$($p.id)' must end in -plane") }
    if ($f.BaseName -ne $p.id) { $fail.Add("$($f.Name): file name must equal id '$($p.id)'") }
    if ($p.isolation_tier -notin @('network', 'host', 'rootless-container', 'qemu-vm')) { $fail.Add("$($p.id): bad isolation_tier '$($p.isolation_tier)'") }
    foreach ($label in @($p.name, $p.purpose) + @($p.may_read) + @($p.may_write) + @($p.may_not)) {
      if ($label -notmatch $script:SafeLabel) { $fail.Add("$($p.id): unsafe label '$label'") }
    }
    $threatIds = @($p.threats | ForEach-Object id)
    foreach ($t in $p.threats) {
      if (@($t.source_ids).Count -eq 0) { $fail.Add("$($p.id)/$($t.id): no source cited") }
      foreach ($sid in $t.source_ids) { if ($sid -notin $srcIds) { $fail.Add("$($p.id)/$($t.id): cites unknown $sid") } }
      foreach ($label in @($t.title, $t.claim)) { if ($label -notmatch $script:SafeLabel) { $fail.Add("$($p.id)/$($t.id): unsafe text") } }
    }
    foreach ($c in $p.controls) {
      if (@($c.source_ids).Count -eq 0) { $fail.Add("$($p.id)/$($c.id): no source cited") }
      foreach ($sid in $c.source_ids) { if ($sid -notin $srcIds) { $fail.Add("$($p.id)/$($c.id): cites unknown $sid") } }
      foreach ($m in $c.mitigates) { if ($m -notin $threatIds) { $fail.Add("$($p.id)/$($c.id): mitigates undeclared $m") } }
      foreach ($label in @($c.title, $c.claim)) { if ($label -notmatch $script:SafeLabel) { $fail.Add("$($p.id)/$($c.id): unsafe text") } }
    }
  }
  foreach ($p in $planes.Values) {
    foreach ($to in $p.flows_to) {
      if (-not $planes.ContainsKey($to)) { $fail.Add("$($p.id): flows_to unknown $to") }
      if ($to -eq $p.id) { $fail.Add("$($p.id): flows to itself") }
    }
  }
  foreach ($id in $planes.Keys) {
    $hasIn = @($planes.Values | Where-Object { $_.flows_to -contains $id }).Count -gt 0
    if (@($planes[$id].flows_to).Count -eq 0 -and -not $hasIn) { $fail.Add("$($id): orphan (no flows in or out)") }
  }
  Write-TabStep 'test' ('  {0} architecture planes' -f $planes.Count)

  if ($fail.Count -eq 0) { Write-TabStep 'test' 'clean' 'Green'; return $true }
  foreach ($x in $fail) { Write-TabStep 'test' ('FAIL ' + $x) 'Red' }
  Write-TabStep 'test' ('{0} failure(s)' -f $fail.Count) 'Red'
  return $false
}

function Get-TabPlanChange {
  <#
  .SYNOPSIS  Translate a saved plan into "what changed inside which boundary".
  .DESCRIPTION
    Reads blueprint/stage.tfplan.json (written by Invoke-TabBuild) and groups
    every resource change by the boundary it belongs to: an architecture plane,
    a source, or the architecture root. For updates it lists which fields moved.
    Writes docs/changes.json and docs/changes.md, prints a summary, and returns
    the change objects.
  #>
  [CmdletBinding()] param(
    [string]$PlanJson = (Join-Path (Get-TabRepoRoot) 'blueprint/stage.tfplan.json')
  )
  $root = Get-TabRepoRoot
  if (-not (Test-Path $PlanJson)) { throw "[changes] $PlanJson not found. Run Invoke-TabBuild -PlanOnly first." }
  $plan = Get-Content $PlanJson -Raw | ConvertFrom-Json
  $out = [System.Collections.Generic.List[object]]::new()

  foreach ($rc in @($plan.resource_changes)) {
    $actions = @($rc.change.actions)
    $action = switch -Exact (($actions -join ',')) {
      'no-op'         { 'unchanged' }
      'create'        { 'added' }
      'delete'        { 'removed' }
      'update'        { 'changed' }
      'delete,create' { 'replaced' }
      'create,delete' { 'replaced' }
      default         { $actions -join ',' }
    }
    $kind = 'architecture'; $boundary = 'architecture'
    if ($rc.address -match '^module\.plane\["([^"]+)"\]')  { $kind = 'plane';  $boundary = $Matches[1] }
    if ($rc.address -match '^module\.source\["([^"]+)"\]') { $kind = 'source'; $boundary = $Matches[1] }

    $fields = @()
    if ($action -in @('changed', 'replaced') -and $rc.change.before -and $rc.change.after) {
      $b = $rc.change.before.input; $a = $rc.change.after.input
      if ($b -and $a) {
        $names = @($b.PSObject.Properties.Name) + @($a.PSObject.Properties.Name) | Sort-Object -Unique
        foreach ($n in $names) {
          $bj = ($b.$n | ConvertTo-Json -Depth 20 -Compress)
          $aj = ($a.$n | ConvertTo-Json -Depth 20 -Compress)
          if ($bj -ne $aj) { $fields += $n }
        }
      }
    }
    $out.Add([pscustomobject]@{ kind = $kind; boundary = $boundary; action = $action; fields = $fields; address = $rc.address })
  }

  $moved = @($out | Where-Object action -ne 'unchanged')
  Write-TabStep 'changes' ('{0} resources in plan, {1} with changes' -f $out.Count, $moved.Count) 'Cyan'
  foreach ($c in $moved) {
    $tail = if (@($c.fields).Count) { ' (' + ($c.fields -join ', ') + ')' } else { '' }
    $color = switch ($c.action) { 'added' { 'Green' } 'removed' { 'Red' } default { 'Yellow' } }
    Write-TabStep 'changes' ('  {0,-9} {1,-6} {2}{3}' -f $c.action, $c.kind, $c.boundary, $tail) $color
  }
  if ($moved.Count -eq 0) { Write-TabStep 'changes' '  nothing changed' 'Green' }

  $docs = Join-Path $root 'docs'
  New-Item -ItemType Directory -Force -Path $docs | Out-Null
  $summary = [ordered]@{
    plan_sha256 = (Get-FileHash -Algorithm SHA256 $PlanJson).Hash.ToLowerInvariant()
    generated   = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    changes     = @($out)
  }
  $json = ($summary | ConvertTo-Json -Depth 8).Replace("`r`n", "`n")
  [IO.File]::WriteAllText((Join-Path $docs 'changes.json'), $json + "`n", [Text.UTF8Encoding]::new($false))

  $md = [Text.StringBuilder]::new()
  [void]$md.AppendLine('# Changes in the last plan')
  [void]$md.AppendLine()
  [void]$md.AppendLine('Each row is one boundary (an architecture plane, a source, or the architecture root) and what the plan does to it.')
  [void]$md.AppendLine()
  [void]$md.AppendLine('| action | kind | boundary | fields |')
  [void]$md.AppendLine('|---|---|---|---|')
  foreach ($c in ($out | Sort-Object action, kind, boundary)) {
    [void]$md.AppendLine(('| {0} | {1} | {2} | {3} |' -f $c.action, $c.kind, $c.boundary, ($c.fields -join ', ')))
  }
  [IO.File]::WriteAllText((Join-Path $docs 'changes.md'), $md.ToString().Replace("`r`n", "`n"), [Text.UTF8Encoding]::new($false))
  Write-TabStep 'changes' 'wrote docs/changes.json and docs/changes.md'
  $out
}

function Get-TabLedger {
  <#
  .SYNOPSIS  Read ledger/ledger.jsonl and verify the hash chain.
  #>
  [CmdletBinding()] param()
  $file = Join-Path (Get-TabRepoRoot) 'ledger/ledger.jsonl'
  if (-not (Test-Path $file)) { Write-TabStep 'ledger' 'no ledger yet'; return }
  $lines = @(Get-Content $file | Where-Object { $_ })
  $sha = [Security.Cryptography.SHA256]::Create()
  $prev = ''
  for ($i = 0; $i -lt $lines.Count; $i++) {
    $entry = $lines[$i] | ConvertFrom-Json
    $ok = ($entry.prev_entry_sha256 -eq $prev)
    $color = if ($ok) { 'Green' } else { 'Red' }
    Write-TabStep 'ledger' ('#{0} {1} inputs {2} plan {3} chain {4}' -f $i, $entry.ts, $entry.input_fingerprint.Substring(0, 12), $entry.plan_sha256.Substring(0, 12), $(if ($ok) { 'ok' } else { 'BROKEN' })) $color
    $prev = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($lines[$i]))) -replace '-', '').ToLowerInvariant()
    $entry
  }
}

function Invoke-TabFetch {
  <#
  .SYNOPSIS  Download, hash and pin sources. Wraps sources/fetch.ps1.
  #>
  [CmdletBinding()] param([switch]$Check, [switch]$Repin)
  $global:LASTEXITCODE = 0
  & (Join-Path (Get-TabRepoRoot) 'sources/fetch.ps1') -Check:$Check -Repin:$Repin
  $LASTEXITCODE
}

function Invoke-TabRender {
  <#
  .SYNOPSIS  Compile docs/architecture.json into HTML and markdown views. Wraps render/render.ps1.
  #>
  [CmdletBinding()] param()
  & (Join-Path (Get-TabRepoRoot) 'render/render.ps1')
}

function Invoke-TabBuild {
  <#
  .SYNOPSIS  Lint, then one pass of the loop. Wraps build.ps1.
  #>
  [CmdletBinding()] param([switch]$SkipFetch, [switch]$PlanOnly)
  if (-not (Test-TabBlueprint)) { throw '[build] lint failed; fix the FAIL lines above before planning.' }
  & (Join-Path (Get-TabRepoRoot) 'build.ps1') -SkipFetch:$SkipFetch -PlanOnly:$PlanOnly
}

Export-ModuleMember -Function Get-TabRepoRoot, Test-TabBlueprint, Get-TabPlanChange, Get-TabLedger, Invoke-TabFetch, Invoke-TabRender, Invoke-TabBuild
