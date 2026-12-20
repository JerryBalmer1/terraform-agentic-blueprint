<#
.SYNOPSIS
  Compile docs/architecture.json into HTML diagrams and markdown, one pair per view.

.DESCRIPTION
  Deterministic. No model in the loop. Reads only the verified architecture that
  terraform emitted; writes docs/index.html and docs/views/<view>.{html,md}.
  Views: infrastructure, flow, security, research.
#>
[CmdletBinding()]
param(
  [string]$Architecture = (Join-Path (Split-Path -Parent $PSScriptRoot) 'docs/architecture.json'),
  [string]$OutDir       = (Join-Path (Split-Path -Parent $PSScriptRoot) 'docs')
)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $Architecture)) { throw "[render] $Architecture not found. Run build.ps1 (terraform output) first." }
$arch = Get-Content $Architecture -Raw | ConvertFrom-Json
$viewDir = Join-Path $OutDir 'views'
New-Item -ItemType Directory -Force -Path $viewDir | Out-Null
Write-Host "[render] architecture $($arch.version) fingerprint $($arch.input_fingerprint.Substring(0,12))"

# ---------- helpers ----------
$planes  = @($arch.planes.PSObject.Properties  | ForEach-Object { $_.Value } | Sort-Object id)
$sources = @($arch.sources.PSObject.Properties | ForEach-Object { $_.Value } | Sort-Object id)
$edges   = @($arch.edges)
$tiers   = @('qemu-vm', 'rootless-container', 'host', 'network')   # top of the stack to the foundation, OSI-style
$tierInfo = @{
  'qemu-vm'            = @{ label = 'QEMU VM (most isolated)';          fill = '#3b2a5c'; stroke = '#b48cff'; css = '#b48cff' }
  'rootless-container' = @{ label = 'Rootless container';               fill = '#1f3d2b'; stroke = '#7bd88f'; css = '#7bd88f' }
  'host'               = @{ label = 'Host (root of trust)';             fill = '#4a3517'; stroke = '#ffb86c'; css = '#ffb86c' }
  'network'            = @{ label = 'Network (foundation, default deny)'; fill = '#1c3350'; stroke = '#6cb6ff'; css = '#6cb6ff' }
}

function Esc-Html([string]$s) {
  if ($null -eq $s) { return '' }
  $s.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;')
}
function Esc-Mermaid([string]$s) {
  # Labels are already restricted to a safe charset by the plane contract; escape again anyway.
  if ($null -eq $s) { return '' }
  $s.Replace('"', '#quot;').Replace('<', '#lt;').Replace('>', '#gt;').Replace('[', '(').Replace(']', ')')
}
function Mid([string]$id) { $id.Replace('-', '_') }   # mermaid-safe node id
function Short([string]$h) { if ($h.Length -gt 12) { $h.Substring(0, 12) } else { $h } }

function Write-Lf([string]$Path, [string]$Text) {
  [IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n"), [Text.UTF8Encoding]::new($false))
  Write-Host "[render] wrote $Path"
}

$css = @'
:root{--bg:#0f1115;--fg:#e6e6e6;--mut:#9aa0a6;--card:#171a21;--line:#2a2f3a;--acc:#6cb6ff;--warn:#ffb86c;--bad:#ff6c6c;--ok:#7bd88f}
@media (prefers-color-scheme: light){:root{--bg:#fafafa;--fg:#1b1b1b;--mut:#5f6368;--card:#fff;--line:#ddd;--acc:#0b63c4;--warn:#b26a00;--bad:#b00020;--ok:#1e7f3c}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:15px/1.5 system-ui,Segoe UI,Roboto,sans-serif}
header{padding:18px 28px;border-bottom:1px solid var(--line);display:flex;gap:18px;align-items:baseline;flex-wrap:wrap}
header h1{margin:0;font-size:20px}header .meta{color:var(--mut);font-family:ui-monospace,Consolas,monospace;font-size:12px}
nav a{color:var(--acc);text-decoration:none;margin-right:14px}nav a.cur{text-decoration:underline}
main{padding:20px 28px;max-width:1400px}section{margin-bottom:34px}
h2{font-size:17px;border-left:3px solid var(--acc);padding-left:10px}h3{font-size:15px;margin:18px 0 6px}
.card{background:var(--card);border:1px solid var(--line);border-radius:8px;padding:14px 16px;margin:10px 0}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(380px,1fr));gap:12px}
table{border-collapse:collapse;width:100%;font-size:14px}th,td{border-bottom:1px solid var(--line);padding:6px 8px;text-align:left;vertical-align:top}
th{color:var(--mut);font-weight:600}code,.mono{font-family:ui-monospace,Consolas,monospace;font-size:12.5px}
.tag{display:inline-block;border:1px solid var(--line);border-radius:999px;padding:0 8px;font-size:12px;color:var(--mut);margin-right:4px}
.tier-host{color:#ffb86c}.tier-rootless-container{color:#7bd88f}.tier-qemu-vm{color:#b48cff}.tier-network{color:#6cb6ff}
.card.tier-network{border-left:4px solid #6cb6ff}.card.tier-host{border-left:4px solid #ffb86c}.card.tier-rootless-container{border-left:4px solid #7bd88f}.card.tier-qemu-vm{border-left:4px solid #b48cff}
.warn{color:var(--warn)}.bad{color:var(--bad)}.mut{color:var(--mut)}
.mermaid{background:var(--card);border:1px solid var(--line);border-radius:8px;padding:10px;overflow:auto}
ul.plain{margin:4px 0;padding-left:18px}
'@

$views = @(
  @{ key = 'index';          title = 'Overview';        file = 'index.html' },
  @{ key = 'infrastructure'; title = 'Infrastructure';  file = 'views/infrastructure.html' },
  @{ key = 'flow';           title = 'Flow';            file = 'views/flow.html' },
  @{ key = 'security';       title = 'Security';        file = 'views/security.html' },
  @{ key = 'research';       title = 'Research';        file = 'views/research.html' },
  @{ key = 'changes';        title = 'Changes';         file = 'views/changes.html' }
)
function Nav([string]$cur, [string]$prefix) {
  ($views | ForEach-Object {
    $cls = if ($_.key -eq $cur) { ' class="cur"' } else { '' }
    "<a$cls href=""$prefix$($_.file)"">$($_.title)</a>"
  }) -join ''
}
function Page([string]$cur, [string]$title, [string]$body, [string]$prefix) {
@"
<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>$(Esc-Html $title) - terraform-agentic-blueprint</title>
<meta name="viewport" content="width=device-width,initial-scale=1"><style>$css</style></head>
<body>
<header><h1>$(Esc-Html $title)</h1><nav>$(Nav $cur $prefix)</nav>
<span class="meta">arch $($arch.version) &middot; inputs $(Short $arch.input_fingerprint) &middot; $($planes.Count) planes &middot; $($sources.Count) sources</span></header>
<main>
$body
</main>
<script type="module">
import mermaid from 'https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.esm.min.mjs';
const dark = matchMedia('(prefers-color-scheme: dark)').matches;
mermaid.initialize({ startOnLoad: true, theme: dark ? 'dark' : 'default', securityLevel: 'strict', flowchart: { curve: 'basis' } });
</script>
</body></html>
"@
}
function MermaidBlock([string]$code) { "<pre class=""mermaid"">`n$code`n</pre>" }
function MdMermaid([string]$code) { "``````mermaid`n$code`n``````" }

# lookups: source -> who cites it
$citedBy = @{}
foreach ($p in $planes) {
  foreach ($t in $p.threats)  { foreach ($sid in $t.source_ids) { $citedBy[$sid] = @($citedBy[$sid]) + @("$($p.id)/$($t.id)") } }
  foreach ($c in $p.controls) { foreach ($sid in $c.source_ids) { $citedBy[$sid] = @($citedBy[$sid]) + @("$($p.id)/$($c.id)") } }
}

# ---------- diagrams ----------
function Diagram-Architecture {
  # Stacked like the OSI model: foundation at the bottom, most isolated at the top.
  # Each isolation tier is a colored band; invisible links force the vertical order.
  $sb = [Text.StringBuilder]::new()
  [void]$sb.AppendLine('flowchart TB')
  $present = @($tiers | Where-Object { $t = $_; @($planes | Where-Object isolation_tier -eq $t).Count -gt 0 })
  foreach ($tier in $present) {
    $info = $tierInfo[$tier]
    [void]$sb.AppendLine("  subgraph tier_$(Mid $tier)[""$(Esc-Mermaid $info.label)""]")
    [void]$sb.AppendLine('    direction LR')
    foreach ($p in @($planes | Where-Object isolation_tier -eq $tier)) {
      [void]$sb.AppendLine("    $(Mid $p.id)[""$(Esc-Mermaid $p.name)""]:::$(Mid $tier)")
    }
    [void]$sb.AppendLine('  end')
  }
  for ($i = 0; $i -lt $present.Count - 1; $i++) {
    [void]$sb.AppendLine("  tier_$(Mid $present[$i]) ~~~ tier_$(Mid $present[$i + 1])")
  }
  foreach ($e in $edges) { [void]$sb.AppendLine("  $(Mid $e.from) --> $(Mid $e.to)") }
  foreach ($tier in $present) {
    $info = $tierInfo[$tier]
    [void]$sb.AppendLine("  classDef $(Mid $tier) fill:$($info.fill),stroke:$($info.stroke),stroke-width:2px,color:#ffffff")
    [void]$sb.AppendLine("  style tier_$(Mid $tier) fill:$($info.fill)33,stroke:$($info.stroke),stroke-width:2px,color:$($info.stroke)")
  }
  $sb.ToString().TrimEnd()
}
function Legend-Html {
  $items = ($tiers | ForEach-Object {
    $info = $tierInfo[$_]
    '<span class="tag" style="border-color:' + $info.css + ';color:' + $info.css + '">' + (Esc-Html $info.label) + '</span>'
  }) -join ' '
  '<p class="mut">Tiers, top to bottom: ' + $items + '</p>'
}
function Diagram-Flow {
  $sb = [Text.StringBuilder]::new()
  [void]$sb.AppendLine('flowchart TD')
  foreach ($p in $planes) { [void]$sb.AppendLine("  $(Mid $p.id)[""$(Esc-Mermaid $p.name)""]") }
  foreach ($e in $edges) {
    $from = $planes | Where-Object id -eq $e.from
    $label = if ($from.may_write.Count -gt 0) { Esc-Mermaid ($from.may_write[0]) } else { '' }
    if ($label) { [void]$sb.AppendLine("  $(Mid $e.from) -- ""$label"" --> $(Mid $e.to)") }
    else        { [void]$sb.AppendLine("  $(Mid $e.from) --> $(Mid $e.to)") }
  }
  $sb.ToString().TrimEnd()
}
function Diagram-Security {
  $sb = [Text.StringBuilder]::new()
  [void]$sb.AppendLine('flowchart LR')
  foreach ($p in $planes) {
    if ($p.threats.Count -eq 0 -and $p.controls.Count -eq 0) { continue }
    [void]$sb.AppendLine("  subgraph $(Mid $p.id)[""$(Esc-Mermaid $p.name)""]")
    foreach ($t in $p.threats)  { [void]$sb.AppendLine("    $(Mid $t.id){{""$(Esc-Mermaid $t.title)""}}") }
    foreach ($c in $p.controls) { [void]$sb.AppendLine("    $(Mid $c.id)[""$(Esc-Mermaid $c.title)""]") }
    [void]$sb.AppendLine('  end')
    foreach ($c in $p.controls) { foreach ($m in $c.mitigates) { [void]$sb.AppendLine("  $(Mid $c.id) -. mitigates .-> $(Mid $m)") } }
  }
  $sb.ToString().TrimEnd()
}
function Diagram-Research {
  $sb = [Text.StringBuilder]::new()
  [void]$sb.AppendLine('flowchart LR')
  foreach ($s in $sources) { [void]$sb.AppendLine("  $(Mid $s.id)[(""$($s.id)"")]") }
  foreach ($p in $planes) {
    foreach ($t in $p.threats)  { foreach ($sid in $t.source_ids) { [void]$sb.AppendLine("  $(Mid $sid) --> $(Mid $t.id){{""$(Esc-Mermaid $t.title)""}}") } }
    foreach ($c in $p.controls) { foreach ($sid in $c.source_ids) { [void]$sb.AppendLine("  $(Mid $sid) --> $(Mid $c.id)[""$(Esc-Mermaid $c.title)""]") } }
  }
  $sb.ToString().TrimEnd()
}

# ---------- shared fragments ----------
function SourceRef([string]$sid) {
  $s = $sources | Where-Object id -eq $sid
  if ($null -eq $s) { return "<span class=""bad"">$sid (unresolved)</span>" }
  "<a href=""$(Esc-Html $s.url)"" title=""$(Esc-Html $s.title)"">$sid</a>"
}
function SourceRefMd([string]$sid) {
  $s = $sources | Where-Object id -eq $sid
  if ($null -eq $s) { return "$sid (unresolved)" }
  "[$sid]($($s.url))"
}
function PlaneCardHtml($p) {
  $tags = ($p.tags.PSObject.Properties | ForEach-Object { "<span class=""tag"">$(Esc-Html $_.Name)=$(Esc-Html $_.Value)</span>" }) -join ''
  $li = { param($arr) if ($arr.Count -eq 0) { '<li class="mut">none</li>' } else { ($arr | ForEach-Object { "<li>$(Esc-Html $_)</li>" }) -join '' } }
@"
<div class="card tier-$($p.isolation_tier)"><h3>$(Esc-Html $p.name) <code>$($p.id)</code> <span class="tier-$($p.isolation_tier)">$($p.isolation_tier)</span></h3>
<p>$(Esc-Html $p.purpose)</p>
<div>$tags</div>
<table><tr><th>may read</th><th>may write</th><th>may not</th></tr>
<tr><td><ul class="plain">$(& $li $p.may_read)</ul></td><td><ul class="plain">$(& $li $p.may_write)</ul></td><td><ul class="plain">$(& $li $p.may_not)</ul></td></tr></table>
<p class="mut">flows to: $(if ($p.flows_to.Count) { ($p.flows_to | ForEach-Object { "<code>$_</code>" }) -join ' ' } else { 'none' })</p>
</div>
"@
}
function PlaneCardMd($p) {
  $tags = ($p.tags.PSObject.Properties | ForEach-Object { "``$($_.Name)=$($_.Value)``" }) -join ' '
  $fmt = { param($arr) if ($arr.Count -eq 0) { '- none' } else { ($arr | ForEach-Object { "- $_" }) -join "`n" } }
@"
### $($p.name) ``$($p.id)``

Isolation tier: **$($p.isolation_tier)**
Tags: $tags

$($p.purpose)

**May read**
$(& $fmt $p.may_read)

**May write**
$(& $fmt $p.may_write)

**May not**
$(& $fmt $p.may_not)

Flows to: $(if ($p.flows_to.Count) { ($p.flows_to | ForEach-Object { '`' + $_ + '`' }) -join ', ' } else { 'none' })
"@
}

# ---------- view: infrastructure ----------
$infraBody = "<section><h2>Architecture planes by isolation tier</h2>$(Legend-Html)$(MermaidBlock (Diagram-Architecture))</section>"
foreach ($tier in $tiers) {
  $in = @($planes | Where-Object isolation_tier -eq $tier)
  if ($in.Count -eq 0) { continue }
  $infraBody += "<section><h2 class=""tier-$tier"">$(Esc-Html $tierInfo[$tier].label)</h2><div class=""grid"">" + (($in | ForEach-Object { PlaneCardHtml $_ }) -join '') + '</div></section>'
}
$infraMd = "# Infrastructure`n`nArchitecture planes stacked like the OSI model: network at the bottom, most isolated tier at the top. Each plane states what it is for, what it may touch and what it must not.`n`n$(MdMermaid (Diagram-Architecture))`n"
foreach ($tier in $tiers) {
  $in = @($planes | Where-Object isolation_tier -eq $tier)
  if ($in.Count -eq 0) { continue }
  $infraMd += "`n## $($tierInfo[$tier].label)`n`n" + (($in | ForEach-Object { PlaneCardMd $_ }) -join "`n")
}
Write-Lf (Join-Path $viewDir 'infrastructure.html') (Page 'infrastructure' 'Infrastructure' $infraBody '../')
Write-Lf (Join-Path $viewDir 'infrastructure.md') $infraMd

# ---------- view: flow ----------
$flowRows = ($edges | ForEach-Object {
  $from = $planes | Where-Object id -eq $_.from
  "<tr><td><code>$($_.from)</code></td><td><code>$($_.to)</code></td><td>$(Esc-Html (($from.may_write) -join '; '))</td></tr>"
}) -join ''
$flowBody = "<section><h2>Artifact flow between planes</h2>$(MermaidBlock (Diagram-Flow))</section><section><h2>Edges</h2><div class=""card""><table><tr><th>from</th><th>to</th><th>what crosses (from.may_write)</th></tr>$flowRows</table></div></section>"
$flowMd = "# Flow`n`nWhat each plane hands to the next. The edge label is the first thing the source plane is allowed to write; the table lists all of them.`n`n$(MdMermaid (Diagram-Flow))`n`n| from | to | what crosses |`n|---|---|---|`n" +
  (($edges | ForEach-Object { $from = $planes | Where-Object id -eq $_.from; "| ``$($_.from)`` | ``$($_.to)`` | $(($from.may_write) -join '; ') |" }) -join "`n") + "`n"
Write-Lf (Join-Path $viewDir 'flow.html') (Page 'flow' 'Flow' $flowBody '../')
Write-Lf (Join-Path $viewDir 'flow.md') $flowMd

# ---------- view: security ----------
$secBody = "<section><h2>Threats and controls</h2>$(MermaidBlock (Diagram-Security))</section>"
$secMd   = "# Security`n`nPer plane: what the cited research says goes wrong there, and which control in the design answers it. A threat with no control is listed as unmitigated.`n`n$(MdMermaid (Diagram-Security))`n"
foreach ($p in $planes) {
  $secBody += "<section><h2>$(Esc-Html $p.name) <code>$($p.id)</code></h2>"
  $secMd   += "`n## $($p.name) ``$($p.id)```n"
  foreach ($t in $p.threats) {
    $unm = if ($p.unmitigated -contains $t.id) { ' <span class="bad">UNMITIGATED</span>' } else { '' }
    $secBody += "<div class=""card""><h3>Threat: $(Esc-Html $t.title) <code>$($t.id)</code>$unm</h3><p>$(Esc-Html $t.claim)</p><p class=""mut"">sources: $(($t.source_ids | ForEach-Object { SourceRef $_ }) -join ' ')</p></div>"
    $secMd   += "`n### Threat: $($t.title) ``$($t.id)``$(if ($p.unmitigated -contains $t.id) { ' (UNMITIGATED)' })`n`n$($t.claim)`n`nSources: $(($t.source_ids | ForEach-Object { SourceRefMd $_ }) -join ', ')`n"
  }
  foreach ($c in $p.controls) {
    $secBody += "<div class=""card""><h3>Control: $(Esc-Html $c.title) <code>$($c.id)</code></h3><p>$(Esc-Html $c.claim)</p><p class=""mut"">mitigates: $(($c.mitigates | ForEach-Object { "<code>$_</code>" }) -join ' ') &middot; sources: $(($c.source_ids | ForEach-Object { SourceRef $_ }) -join ' ')</p></div>"
    $secMd   += "`n### Control: $($c.title) ``$($c.id)```n`n$($c.claim)`n`nMitigates: $(($c.mitigates | ForEach-Object { '`' + $_ + '`' }) -join ', ')  `nSources: $(($c.source_ids | ForEach-Object { SourceRefMd $_ }) -join ', ')`n"
  }
  $secBody += '</section>'
}
Write-Lf (Join-Path $viewDir 'security.html') (Page 'security' 'Security' $secBody '../')
Write-Lf (Join-Path $viewDir 'security.md') $secMd

# ---------- view: research ----------
$srcRows = ($sources | ForEach-Object {
  $cb = @($citedBy[$_.id])
  "<tr><td><code>$($_.id)</code></td><td><a href=""$(Esc-Html $_.url)"">$(Esc-Html $_.title)</a><br><span class=""mut"">$(Esc-Html (($_.authors) -join ', '))</span></td><td class=""mono"">$($_.sha256)<br><span class=""mut"">$($_.kind) &middot; retrieved $($_.retrieved_at)</span></td><td>$(if ($cb.Count) { ($cb | ForEach-Object { "<code>$_</code>" }) -join '<br>' } else { '<span class="warn">uncited</span>' })</td></tr>"
}) -join ''
$resBody = "<section><h2>Sources to the threats and controls they ground</h2>$(MermaidBlock (Diagram-Research))</section><section><h2>Registry</h2><div class=""card""><table><tr><th>id</th><th>source</th><th>pinned content</th><th>cited by</th></tr>$srcRows</table></div></section>"
if ($arch.uncited_sources.Count -gt 0) { $resBody += "<section><p class=""warn"">Uncited sources: $(($arch.uncited_sources) -join ', '). They are pinned but no decision rests on them.</p></section>" }
$resMd = "# Research`n`nEvery threat and control in the blueprint cites at least one pinned source. A source is a point-in-time download identified by its sha256; the original URL is kept so drift can be checked.`n`n$(MdMermaid (Diagram-Research))`n`n| id | title | authors | kind | sha256 | retrieved | cited by |`n|---|---|---|---|---|---|---|`n" +
  (($sources | ForEach-Object { "| ``$($_.id)`` | [$($_.title)]($($_.url)) | $(($_.authors) -join ', ') | $($_.kind) | ``$($_.sha256)`` | $($_.retrieved_at) | $((@($citedBy[$_.id]) | ForEach-Object { '`' + $_ + '`' }) -join ', ') |" }) -join "`n") + "`n"
Write-Lf (Join-Path $viewDir 'research.html') (Page 'research' 'Research' $resBody '../')
Write-Lf (Join-Path $viewDir 'research.md') $resMd


# ---------- view: changes (from the last plan) ----------
$changesFile = Join-Path $OutDir 'changes.json'
if (Test-Path $changesFile) {
  $ch = Get-Content $changesFile -Raw | ConvertFrom-Json
  $rows = @($ch.changes | Sort-Object action, kind, boundary)
  $moved = @($rows | Where-Object action -ne 'unchanged')
  $actColor = @{ added = '#7bd88f'; removed = '#ff6c6c'; changed = '#ffb86c'; replaced = '#ffb86c'; unchanged = '#9aa0a6' }
  $trs = ($rows | ForEach-Object {
    $c = $actColor[$_.action]; if (-not $c) { $c = '#ffb86c' }
    '<tr><td style="color:' + $c + '">' + (Esc-Html $_.action) + '</td><td>' + (Esc-Html $_.kind) + '</td><td><code>' + (Esc-Html $_.boundary) + '</code></td><td>' + (Esc-Html (@($_.fields) -join ', ')) + '</td></tr>'
  }) -join ''
  $chBody = '<section><h2>' + $moved.Count + ' of ' + $rows.Count + ' boundaries change in the last plan</h2>' +
    '<p class="mut mono">plan ' + (Short $ch.plan_sha256) + ' &middot; generated ' + (Esc-Html $ch.generated) + '</p>' +
    '<div class="card"><table><tr><th>action</th><th>kind</th><th>boundary</th><th>fields that moved</th></tr>' + $trs + '</table></div></section>'
  Write-Lf (Join-Path $viewDir 'changes.html') (Page 'changes' 'Changes' $chBody '../')
} else {
  Write-Lf (Join-Path $viewDir 'changes.html') (Page 'changes' 'Changes' '<section><p class="mut">No plan has been summarized yet. Run Invoke-TabBuild.</p></section>' '../')
}

# ---------- index ----------
$threatCount  = ($planes | ForEach-Object { $_.threats.Count }  | Measure-Object -Sum).Sum
$controlCount = ($planes | ForEach-Object { $_.controls.Count } | Measure-Object -Sum).Sum
$unmit        = @($planes | ForEach-Object { $_.unmitigated }).Count
$idxBody = @"
<section><h2>Architecture planes</h2>$(Legend-Html)$(MermaidBlock (Diagram-Architecture))</section>
<section><div class="grid">
<div class="card"><h3><a href="views/infrastructure.html">Infrastructure</a></h3><p>$($planes.Count) planes across $(@($planes | Select-Object -Expand isolation_tier -Unique).Count) isolation tiers. What each one may read, write and must not touch.</p></div>
<div class="card"><h3><a href="views/flow.html">Flow</a></h3><p>$($edges.Count) edges. Which artifact crosses each boundary.</p></div>
<div class="card"><h3><a href="views/security.html">Security</a></h3><p>$threatCount threats, $controlCount controls, $unmit unmitigated. Every one cites a pinned source.</p></div>
<div class="card"><h3><a href="views/research.html">Research</a></h3><p>$($sources.Count) pinned sources. Hashes, URLs, and what each one grounds.</p></div>
</div></section>
<section><p class="mut mono">input fingerprint $($arch.input_fingerprint)</p></section>
"@
Write-Lf (Join-Path $OutDir 'index.html') (Page 'index' 'terraform-agentic-blueprint' $idxBody '')
Write-Host "[render] done"
