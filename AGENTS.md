# AGENTS.md

You are reading the blueprint of an agentic system expressed as Terraform data contracts. Read this file, then `docs/index.html` or the markdown under `docs/views/`.

## Tools

All operations go through one PowerShell module. List them with `Get-Command -Module TerraformAgenticBlueprint`.

```powershell
Import-Module ./tools/TerraformAgenticBlueprint
```

| tool | effect | you may run it |
|---|---|---|
| `Test-TabBlueprint` | lint: parse scripts, check ids, labels, citations, flows | yes |
| `Get-TabPlanChange` | summarize the last plan as "what changed inside which boundary" | yes |
| `Get-TabLedger` | read the ledger and verify its hash chain | yes |
| `Invoke-TabBuild -PlanOnly` | lint, then plan; writes docs/changes.* | yes |
| `Invoke-TabBuild` | lint, plan, apply, render, ledger entry | no, human only |
| `Invoke-TabFetch` | download and pin sources | no, human only |
| `Invoke-TabRender` | regenerate docs/ from docs/architecture.json | yes |

## What you may do here

- Edit `blueprint/architecture-planes/*.json` and `sources/registry.json`.
- Add a plane: one new file under `blueprint/architecture-planes/`, id `<name>-plane` (file named the same), connected by `flows_to` from or to an existing plane.
- Add a threat or control: it must cite at least one `SRC-###` that exists in the registry, and a control must name the threat ids it mitigates.
- Add a source: registry entry with empty `sha256`. The human runs `sources/fetch.ps1`; you do not fetch.

## What you may not do

- Edit anything under `modules/`, `render/`, `tools/`, `build.ps1`, or the ledger.
- Put a character outside `A-Z a-z 0-9 space . , : ; ( ) ' / _ -` into any label, title or claim. They are rejected at plan.
- Make a claim that a source does not support. The claim field states what the cited source establishes, in one sentence.
- Commit, push or tag. Stage changes and stop with a report of what changed and why.

## How the gate works

`terraform plan` is the reviewer. It fails on: unsafe characters, an unresolved source or plane id, a control that mitigates an undeclared threat, a source whose file on disk does not hash to its pin, or a plane with no edges. If plan passes, the architecture is accepted and `docs/` is regenerated from it.
