# Infrastructure

Architecture planes stacked like the OSI model: network at the bottom, most isolated tier at the top. Each plane states what it is for, what it may touch and what it must not.

```mermaid
flowchart TB
  subgraph tier_rootless_container["Rootless container"]
    direction LR
    agent_runtime_plane["Agent runtime"]:::rootless_container
    context_plane["Context plane"]:::rootless_container
    render_plane["Render plane"]:::rootless_container
    source_plane["Source plane"]:::rootless_container
  end
  subgraph tier_host["Host (root of trust)"]
    direction LR
    control_plane["Control plane"]:::host
    policy_plane["Policy plane"]:::host
  end
  subgraph tier_network["Network (foundation, default deny)"]
    direction LR
    network_plane["Network plane"]:::network
  end
  tier_rootless_container ~~~ tier_host
  tier_host ~~~ tier_network
  agent_runtime_plane --> control_plane
  context_plane --> agent_runtime_plane
  control_plane --> policy_plane
  control_plane --> render_plane
  network_plane --> source_plane
  policy_plane --> control_plane
  render_plane --> context_plane
  source_plane --> context_plane
  source_plane --> policy_plane
  classDef rootless_container fill:#1f3d2b,stroke:#7bd88f,stroke-width:2px,color:#ffffff
  style tier_rootless_container fill:#1f3d2b33,stroke:#7bd88f,stroke-width:2px,color:#7bd88f
  classDef host fill:#4a3517,stroke:#ffb86c,stroke-width:2px,color:#ffffff
  style tier_host fill:#4a351733,stroke:#ffb86c,stroke-width:2px,color:#ffb86c
  classDef network fill:#1c3350,stroke:#6cb6ff,stroke-width:2px,color:#ffffff
  style tier_network fill:#1c335033,stroke:#6cb6ff,stroke-width:2px,color:#6cb6ff
```

## Rootless container

### Agent runtime `agent-runtime-plane`

Isolation tier: **rootless-container**
Tags: `layer=ai` `owner=agent` `trust=untrusted`

Where the coding agent runs. Sees a compiled, sanitized view of the corpus and the current stage contract. Authors exactly one artifact per stage.

**May read**
- compiled_view.json
- stage_contract.json
- execution_mode.json
- last_rejection.json

**May write**
- outbox/stage_N_input.tfvars.json

**May not**
- terraform state
- raw sources
- blueprint module internals
- network egress
- host filesystem

Flows to: `control-plane`
### Context plane `context-plane`

Isolation tier: **rootless-container**
Tags: `layer=ai` `owner=harness` `trust=semi-trusted`

Builds what the agent is allowed to see. Compiles pinned sources into compiled_view.json with every external string wrapped as untrusted data. This is where the context-engineering methods live.

**May read**
- sources/raw/ (pinned hashes only)
- sources/registry.json
- docs/architecture.json

**May write**
- compiled_view.json
- stage_contract.json

**May not**
- pass raw document text through unwrapped
- include state or module internals in the view

Flows to: `agent-runtime-plane`
### Render plane `render-plane`

Isolation tier: **rootless-container**
Tags: `layer=infrastructure` `owner=harness` `trust=semi-trusted`

Deterministic compiler from docs/architecture.json to HTML diagrams and markdown. No model in the loop. Labels are already constrained to a safe character set by the plane contract.

**May read**
- docs/architecture.json

**May write**
- docs/views/
- docs/index.html

**May not**
- read sources/raw
- read state
- accept labels outside the safe set

Flows to: `context-plane`
### Source plane `source-plane`

Isolation tier: **rootless-container**
Tags: `layer=infrastructure` `owner=harness` `trust=semi-trusted`

Downloads approved documents, hashes them, pins them in the registry. The only plane with outbound network, limited to the allowlisted hosts in the registry.

**May read**
- sources/registry.json
- allowlisted https hosts

**May write**
- sources/raw/
- sources/registry.json (sha256, retrieved_at only)

**May not**
- fetch a host not in the registry
- overwrite a pinned hash without a ledger event

Flows to: `context-plane`, `policy-plane`
## Host (root of trust)

### Control plane `control-plane`

Isolation tier: **host**
Tags: `layer=infrastructure` `owner=human` `trust=root`

Runs the harness: terraform init, plan, apply, and the ledger. Holds state. Nothing the agent writes reaches here except through the outbox.

**May read**
- blueprint modules (read-only, hash-pinned)
- sources/registry.json
- agent outbox

**May write**
- terraform state
- ledger/
- docs/architecture.json

**May not**
- edit blueprint modules during a run
- accept an outbox artifact that fails plan

Flows to: `policy-plane`, `render-plane`
### Policy plane `policy-plane`

Isolation tier: **host**
Tags: `layer=security` `owner=human` `trust=root`

The gates. Terraform type validation catches malformed input; hash preconditions catch drift; the stage chain requires the prior verified hash. A semantic gate (OPA on plan JSON) is the next addition.

**May read**
- plan JSON
- sources/registry.json
- blueprint modules

**May write**
- verdict (accept or reject with diagnostics)
- last_rejection.json

**May not**
- be edited by the agent
- pass a stage whose inputs reference an unverified hash

Flows to: `control-plane`
## Network (foundation, default deny)

### Network plane `network-plane`

Isolation tier: **network**
Tags: `layer=infrastructure` `owner=human` `trust=root`

The foundation. Decides which plane can open a connection to what. Default deny; the source plane is the only one with egress, and only to hosts in the source registry.

**May read**
- sources/registry.json (allowed hosts)

**May write**
- egress allowlist for the source plane

**May not**
- give the agent runtime any egress
- allow a host not in the registry

Flows to: `source-plane`