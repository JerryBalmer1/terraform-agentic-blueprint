# Research

Every threat and control in the blueprint cites at least one pinned source. A source is a point-in-time download identified by its sha256; the original URL is kept so drift can be checked.

```mermaid
flowchart LR
  SRC_001[("SRC-001")]
  SRC_002[("SRC-002")]
  SRC_003[("SRC-003")]
  SRC_004[("SRC-004")]
  SRC_005[("SRC-005")]
  SRC_001 --> THR_indirect_injection{{"Instructions hidden in retrieved data hijack the agent"}}
  SRC_005 --> THR_indirect_injection{{"Instructions hidden in retrieved data hijack the agent"}}
  SRC_004 --> THR_tool_return_hijack{{"Data returned by a tool call redirects the agent to the attacker's task"}}
  SRC_002 --> CTL_filesystem_fence["Raw corpus, state and module internals are not mounted into the agent container"]
  SRC_002 --> CTL_typed_outbox["The only output is a typed tfvars artifact checked by the plan"]
  SRC_003 --> CTL_typed_outbox["The only output is a typed tfvars artifact checked by the plan"]
  SRC_001 --> THR_data_instruction_blur{{"The model cannot tell retrieved text from instructions"}}
  SRC_004 --> THR_data_instruction_blur{{"The model cannot tell retrieved text from instructions"}}
  SRC_003 --> CTL_control_data_split["Control flow is fixed by the stage contract; retrieved data can only fill values"]
  SRC_002 --> CTL_context_minimization["The view carries only the fields the stage needs"]
  SRC_005 --> THR_excessive_agency{{"Harness grants the agent more reach than the task needs"}}
  SRC_002 --> CTL_single_outbox["Agent output enters the control plane through one typed artifact only"]
  SRC_005 --> CTL_single_outbox["Agent output enters the control plane through one typed artifact only"]
  SRC_003 --> THR_exfiltration{{"Agent sends private data out over the network"}}
  SRC_005 --> THR_exfiltration{{"Agent sends private data out over the network"}}
  SRC_002 --> CTL_default_deny_egress["No egress except the source plane to registry hosts"]
  SRC_003 --> CTL_default_deny_egress["No egress except the source plane to registry hosts"]
  SRC_002 --> THR_well_formed_garbage{{"Output that type-checks but violates intent"}}
  SRC_003 --> CTL_layered_gates["Type check, then hash chain, then semantic policy"]
  SRC_002 --> CTL_layered_gates["Type check, then hash chain, then semantic policy"]
  SRC_001 --> THR_label_injection{{"Hostile text in a label breaks out of the diagram syntax"}}
  SRC_001 --> CTL_typed_labels["Labels are validated at the module boundary and escaped again at render"]
  SRC_003 --> CTL_typed_labels["Labels are validated at the module boundary and escaped again at render"]
  SRC_005 --> THR_poisoned_source{{"An approved document changes upstream or was adversarial from the start"}}
  SRC_001 --> THR_poisoned_source{{"An approved document changes upstream or was adversarial from the start"}}
  SRC_005 --> CTL_content_address["Every source is stored and referenced by sha256; drift fails the plan"]
```

| id | title | authors | kind | sha256 | retrieved | cited by |
|---|---|---|---|---|---|---|
| `SRC-001` | [Not what you've signed up for: Compromising Real-World LLM-Integrated Applications with Indirect Prompt Injection](https://arxiv.org/pdf/2302.12173) | Kai Greshake, Sahar Abdelnabi, Shailesh Mishra, Christoph Endres, Thorsten Holz, Mario Fritz | pdf | `428e23e8c7e4f89310e113e38d082b3f65548a8b887188ebc536099061800e81` | 12/20/2026 02:01:14 | ``, `agent-runtime-plane/THR-indirect-injection`, `context-plane/THR-data-instruction-blur`, `render-plane/THR-label-injection`, `render-plane/CTL-typed-labels`, `source-plane/THR-poisoned-source` |
| `SRC-002` | [Design Patterns for Securing LLM Agents against Prompt Injections](https://arxiv.org/pdf/2506.08837) | Luca Beurer-Kellner, Beat Buesser, Ana-Maria Cretu, Edoardo Debenedetti, Daniel Dobos, Daniel Fabian, Marc Fischer, David Froelicher, Kathrin Grosse, Daniel Naeff, Ezinwanne Ozoani, Andrew Paverd, Florian Tramer, Vaclav Volhejn | pdf | `3e445ecb3d02251ad6a6fd2d9e8f6cde720dbf089a400468bc241896e75490f6` | 12/20/2026 02:01:15 | ``, `agent-runtime-plane/CTL-filesystem-fence`, `agent-runtime-plane/CTL-typed-outbox`, `context-plane/CTL-context-minimization`, `control-plane/CTL-single-outbox`, `network-plane/CTL-default-deny-egress`, `policy-plane/THR-well-formed-garbage`, `policy-plane/CTL-layered-gates` |
| `SRC-003` | [Defeating Prompt Injections by Design (CaMeL)](https://arxiv.org/pdf/2503.18813) | Edoardo Debenedetti, Ilia Shumailov, Tianqi Fan, Jamie Hayes, Nicholas Carlini, Daniel Fabian, Christoph Kern, Chongyang Shi, Andreas Terzis, Florian Tramer | pdf | `f0c8aa7efcb5b17ff915a0d11bb3ce9ff224dde8c2da79c50a5fc8117fd69410` | 12/20/2026 02:01:15 | ``, `agent-runtime-plane/CTL-typed-outbox`, `context-plane/CTL-control-data-split`, `network-plane/THR-exfiltration`, `network-plane/CTL-default-deny-egress`, `policy-plane/CTL-layered-gates`, `render-plane/CTL-typed-labels` |
| `SRC-004` | [AgentDojo: A Dynamic Environment to Evaluate Prompt Injection Attacks and Defenses for LLM Agents](https://arxiv.org/pdf/2406.13352) | Edoardo Debenedetti, Jie Zhang, Mislav Balunovic, Luca Beurer-Kellner, Marc Fischer, Florian Tramer | pdf | `349884fffbf43282591c5accffd57bb651632f38e412fe303114941bdd111b05` | 12/20/2026 02:01:15 | ``, `agent-runtime-plane/THR-tool-return-hijack`, `context-plane/THR-data-instruction-blur` |
| `SRC-005` | [OWASP Top 10 for LLM Applications 2025](https://genai.owasp.org/resource/owasp-top-10-for-llm-applications-2025/) | OWASP GenAI Security Project | html | `470e8c7dd5acc45b16915afb28ebc2607bae2d1e31788536486203f03f7cd8e1` | 12/20/2026 02:01:15 | ``, `agent-runtime-plane/THR-indirect-injection`, `control-plane/THR-excessive-agency`, `control-plane/CTL-single-outbox`, `network-plane/THR-exfiltration`, `source-plane/THR-poisoned-source`, `source-plane/CTL-content-address` |
