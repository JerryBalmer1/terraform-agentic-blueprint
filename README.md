# terraform-agentic-blueprint

Terraform as the type system and gate for an agentic architecture. Nothing here provisions infrastructure.

- `blueprint/architecture-planes/*.json` — one file per plane: purpose, isolation tier, what it may read/write/must not, threats, controls. Every threat and control cites a source id.
- `sources/registry.json` — the allowlist of sources. Each is pinned by sha256 of a point-in-time download. Downloads live in `sources/raw/` (gitignored); the hashes are the record.
- `modules/` — the contracts. `terraform plan` refuses the architecture if a label is unsafe, a citation does not resolve, a hash does not match, or a plane is disconnected.
- `docs/` — generated. `index.html` plus one HTML and one markdown per view: infrastructure, flow, security, research.
- `tools/TerraformAgenticBlueprint/` — the PowerShell module every operation goes through.
- `.terraform/` — Terraform's scratch space. Gitignored, safe to delete, not part of the design.
- `ledger/ledger.jsonl` — one line per apply: input fingerprint, plan hash, registry hash, previous entry hash.

## Run

```powershell
Import-Module .\tools\TerraformAgenticBlueprint
Test-TabBlueprint              # lint without Terraform
Invoke-TabBuild -PlanOnly      # plan, and say which boundaries change
Invoke-TabBuild                # full loop: plan, apply, render, ledger
Invoke-TabFetch -Check         # has anything upstream changed?
Get-TabLedger                  # verify the ledger hash chain
```

Requires Terraform >= 1.5 and PowerShell 7. No providers are downloaded; `terraform_data` is built in.

## Adding a source

Append an entry to `sources/registry.json` with an empty `sha256`, run `.\sources\fetch.ps1`, then cite its id from a plane. A source nothing cites is reported as uncited; a citation to an id not in the registry fails the plan.
