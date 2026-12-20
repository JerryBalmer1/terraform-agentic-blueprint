# Flow

What each plane hands to the next. The edge label is the first thing the source plane is allowed to write; the table lists all of them.

```mermaid
flowchart TD
  agent_runtime_plane["Agent runtime"]
  context_plane["Context plane"]
  control_plane["Control plane"]
  network_plane["Network plane"]
  policy_plane["Policy plane"]
  render_plane["Render plane"]
  source_plane["Source plane"]
  agent_runtime_plane -- "outbox/stage_N_input.tfvars.json" --> control_plane
  context_plane -- "compiled_view.json" --> agent_runtime_plane
  control_plane -- "terraform state" --> policy_plane
  control_plane -- "terraform state" --> render_plane
  network_plane -- "egress allowlist for the source plane" --> source_plane
  policy_plane -- "verdict (accept or reject with diagnostics)" --> control_plane
  render_plane -- "docs/views/" --> context_plane
  source_plane -- "sources/raw/" --> context_plane
  source_plane -- "sources/raw/" --> policy_plane
```

| from | to | what crosses |
|---|---|---|
| `agent-runtime-plane` | `control-plane` | outbox/stage_N_input.tfvars.json |
| `context-plane` | `agent-runtime-plane` | compiled_view.json; stage_contract.json |
| `control-plane` | `policy-plane` | terraform state; ledger/; docs/architecture.json |
| `control-plane` | `render-plane` | terraform state; ledger/; docs/architecture.json |
| `network-plane` | `source-plane` | egress allowlist for the source plane |
| `policy-plane` | `control-plane` | verdict (accept or reject with diagnostics); last_rejection.json |
| `render-plane` | `context-plane` | docs/views/; docs/index.html |
| `source-plane` | `context-plane` | sources/raw/; sources/registry.json (sha256, retrieved_at only) |
| `source-plane` | `policy-plane` | sources/raw/; sources/registry.json (sha256, retrieved_at only) |
