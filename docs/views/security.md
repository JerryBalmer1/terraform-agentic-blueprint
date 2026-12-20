# Security

Per plane: what the cited research says goes wrong there, and which control in the design answers it. A threat with no control is listed as unmitigated.

```mermaid
flowchart LR
  subgraph agent_runtime_plane["Agent runtime"]
    THR_indirect_injection{{"Instructions hidden in retrieved data hijack the agent"}}
    THR_tool_return_hijack{{"Data returned by a tool call redirects the agent to the attacker's task"}}
    CTL_filesystem_fence["Raw corpus, state and module internals are not mounted into the agent container"]
    CTL_typed_outbox["The only output is a typed tfvars artifact checked by the plan"]
  end
  CTL_filesystem_fence -. mitigates .-> THR_indirect_injection
  CTL_typed_outbox -. mitigates .-> THR_indirect_injection
  CTL_typed_outbox -. mitigates .-> THR_tool_return_hijack
  subgraph context_plane["Context plane"]
    THR_data_instruction_blur{{"The model cannot tell retrieved text from instructions"}}
    CTL_control_data_split["Control flow is fixed by the stage contract; retrieved data can only fill values"]
    CTL_context_minimization["The view carries only the fields the stage needs"]
  end
  CTL_control_data_split -. mitigates .-> THR_data_instruction_blur
  CTL_context_minimization -. mitigates .-> THR_data_instruction_blur
  subgraph control_plane["Control plane"]
    THR_excessive_agency{{"Harness grants the agent more reach than the task needs"}}
    CTL_single_outbox["Agent output enters the control plane through one typed artifact only"]
  end
  CTL_single_outbox -. mitigates .-> THR_excessive_agency
  subgraph network_plane["Network plane"]
    THR_exfiltration{{"Agent sends private data out over the network"}}
    CTL_default_deny_egress["No egress except the source plane to registry hosts"]
  end
  CTL_default_deny_egress -. mitigates .-> THR_exfiltration
  subgraph policy_plane["Policy plane"]
    THR_well_formed_garbage{{"Output that type-checks but violates intent"}}
    CTL_layered_gates["Type check, then hash chain, then semantic policy"]
  end
  CTL_layered_gates -. mitigates .-> THR_well_formed_garbage
  subgraph render_plane["Render plane"]
    THR_label_injection{{"Hostile text in a label breaks out of the diagram syntax"}}
    CTL_typed_labels["Labels are validated at the module boundary and escaped again at render"]
  end
  CTL_typed_labels -. mitigates .-> THR_label_injection
  subgraph source_plane["Source plane"]
    THR_poisoned_source{{"An approved document changes upstream or was adversarial from the start"}}
    CTL_content_address["Every source is stored and referenced by sha256; drift fails the plan"]
  end
  CTL_content_address -. mitigates .-> THR_poisoned_source
```

## Agent runtime `agent-runtime-plane`

### Threat: Instructions hidden in retrieved data hijack the agent `THR-indirect-injection`

SRC-001 demonstrates that prompts planted in data an LLM later retrieves can fully compromise LLM-integrated applications without direct access to the model.

Sources: [SRC-001](https://arxiv.org/pdf/2302.12173), [SRC-005](https://genai.owasp.org/resource/owasp-top-10-for-llm-applications-2025/)

### Threat: Data returned by a tool call redirects the agent to the attacker's task `THR-tool-return-hijack`

SRC-004 benchmarks agents executing tools over untrusted data and shows injections in tool returns succeed against state-of-the-art agents in a measurable share of cases.

Sources: [SRC-004](https://arxiv.org/pdf/2406.13352)

### Control: Raw corpus, state and module internals are not mounted into the agent container `CTL-filesystem-fence`

SRC-002 argues that reliable protection comes from constraining what the agent can reach and do, since heuristic defenses on the model itself remain brittle.

Mitigates: `THR-indirect-injection`  
Sources: [SRC-002](https://arxiv.org/pdf/2506.08837)

### Control: The only output is a typed tfvars artifact checked by the plan `CTL-typed-outbox`

Plan-then-execute and code-then-execute patterns in SRC-002 fix the action set before untrusted data is read, so injected text cannot add actions.

Mitigates: `THR-indirect-injection`, `THR-tool-return-hijack`  
Sources: [SRC-002](https://arxiv.org/pdf/2506.08837), [SRC-003](https://arxiv.org/pdf/2503.18813)

## Context plane `context-plane`

### Threat: The model cannot tell retrieved text from instructions `THR-data-instruction-blur`

SRC-001 and SRC-004 both locate the root problem in LLMs operating on text with no formal separation between instructions and data.

Sources: [SRC-001](https://arxiv.org/pdf/2302.12173), [SRC-004](https://arxiv.org/pdf/2406.13352)

### Control: Control flow is fixed by the stage contract; retrieved data can only fill values `CTL-control-data-split`

CaMeL (SRC-003) extracts control and data flow from the trusted query so untrusted data can never alter program flow, and tracks capabilities on every value.

Mitigates: `THR-data-instruction-blur`  
Sources: [SRC-003](https://arxiv.org/pdf/2503.18813)

### Control: The view carries only the fields the stage needs `CTL-context-minimization`

Context minimization is one of the six patterns in SRC-002: remove untrusted content from context once it has served its purpose.

Mitigates: `THR-data-instruction-blur`  
Sources: [SRC-002](https://arxiv.org/pdf/2506.08837)

## Control plane `control-plane`

### Threat: Harness grants the agent more reach than the task needs `THR-excessive-agency`

OWASP LLM06:2025 Excessive Agency names over-broad permissions and autonomy as a top-ten risk class for LLM applications.

Sources: [SRC-005](https://genai.owasp.org/resource/owasp-top-10-for-llm-applications-2025/)

### Control: Agent output enters the control plane through one typed artifact only `CTL-single-outbox`

Restricting the set of actions an agent can take, rather than trusting the model to behave, is the shared premise of the design patterns in SRC-002.

Mitigates: `THR-excessive-agency`  
Sources: [SRC-002](https://arxiv.org/pdf/2506.08837), [SRC-005](https://genai.owasp.org/resource/owasp-top-10-for-llm-applications-2025/)

## Network plane `network-plane`

### Threat: Agent sends private data out over the network `THR-exfiltration`

SRC-003 treats exfiltration of private data over unauthorized data flows as a core attack outcome and blocks it with capabilities on every value.

Sources: [SRC-003](https://arxiv.org/pdf/2503.18813), [SRC-005](https://genai.owasp.org/resource/owasp-top-10-for-llm-applications-2025/)

### Control: No egress except the source plane to registry hosts `CTL-default-deny-egress`

Removing the tools and channels an injected instruction could use is the constraint-first approach argued in SRC-002; with no route out, nothing can leave.

Mitigates: `THR-exfiltration`  
Sources: [SRC-002](https://arxiv.org/pdf/2506.08837), [SRC-003](https://arxiv.org/pdf/2503.18813)

## Policy plane `policy-plane`

### Threat: Output that type-checks but violates intent `THR-well-formed-garbage`

SRC-002 notes that defenses which only check form remain heuristic; placeholder values satisfy a schema while subverting the design.

Sources: [SRC-002](https://arxiv.org/pdf/2506.08837)

### Control: Type check, then hash chain, then semantic policy `CTL-layered-gates`

SRC-003 enforces security policies at each tool call on top of flow separation, showing that structural checks and policy checks are complementary layers.

Mitigates: `THR-well-formed-garbage`  
Sources: [SRC-003](https://arxiv.org/pdf/2503.18813), [SRC-002](https://arxiv.org/pdf/2506.08837)

## Render plane `render-plane`

### Threat: Hostile text in a label breaks out of the diagram syntax `THR-label-injection`

SRC-001 shows injected text riding along in retrieved content; a diagram label built from such content is the same channel in a different syntax.

Sources: [SRC-001](https://arxiv.org/pdf/2302.12173)

### Control: Labels are validated at the module boundary and escaped again at render `CTL-typed-labels`

Treating all externally sourced strings as data, never as syntax, follows the data and instruction separation argued in SRC-001 and SRC-003.

Mitigates: `THR-label-injection`  
Sources: [SRC-001](https://arxiv.org/pdf/2302.12173), [SRC-003](https://arxiv.org/pdf/2503.18813)

## Source plane `source-plane`

### Threat: An approved document changes upstream or was adversarial from the start `THR-poisoned-source`

OWASP LLM03:2025 Supply Chain and LLM04:2025 Data and Model Poisoning cover compromised third-party content entering the pipeline.

Sources: [SRC-005](https://genai.owasp.org/resource/owasp-top-10-for-llm-applications-2025/), [SRC-001](https://arxiv.org/pdf/2302.12173)

### Control: Every source is stored and referenced by sha256; drift fails the plan `CTL-content-address`

Pinning retrieved content by hash makes an upstream change a visible diff rather than a silent refresh; SRC-005 lists integrity verification of third-party content as a supply-chain mitigation.

Mitigates: `THR-poisoned-source`  
Sources: [SRC-005](https://genai.owasp.org/resource/owasp-top-10-for-llm-applications-2025/)
