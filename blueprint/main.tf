# blueprint (root module)
#
# Terraform here is not provisioning anything. It is the type system and the
# gate: planes and sources are data, the modules are contracts, and `plan`
# either accepts the whole architecture or refuses it. `apply` records the
# accepted shape in state; the diff between applies is the ledger event.

terraform {
  required_version = ">= 1.5.0"
}

locals {
  repo_root = abspath("${path.module}/..")

  registry = jsondecode(file("${local.repo_root}/sources/registry.json"))
  sources  = { for s in local.registry.sources : s.id => s }

  plane_files = fileset("${path.module}/architecture-planes", "*.json")
  planes = {
    for f in local.plane_files :
    jsondecode(file("${path.module}/architecture-planes/${f}")).id => jsondecode(file("${path.module}/architecture-planes/${f}"))
  }

  # Inputs fingerprint: the content-address of everything the plan was built from.
  input_fingerprint = sha256(join("\n", concat(
    [file("${local.repo_root}/sources/registry.json")],
    [for f in sort(tolist(local.plane_files)) : file("${path.module}/architecture-planes/${f}")],
  )))
}

module "source" {
  source   = "../modules/source"
  for_each = local.sources

  record  = each.value
  raw_dir = "${local.repo_root}/sources/raw"
}

module "plane" {
  source   = "../modules/plane"
  for_each = local.planes

  plane            = each.value
  known_source_ids = toset(keys(local.sources))
  known_plane_ids  = toset(keys(local.planes))
}

# Whole-graph invariants that no single plane can see.
locals {
  all_edges = flatten([
    for id, p in local.planes : [for t in p.flows_to : { from = id, to = t }]
  ])
  planes_with_edges = toset(flatten([for e in local.all_edges : [e.from, e.to]]))
  orphan_planes     = setsubtract(toset(keys(local.planes)), local.planes_with_edges)
  all_cited_sources = toset(flatten([for id, p in module.plane : p.plane.cited_sources]))
  uncited_sources   = setsubtract(toset(keys(local.sources)), local.all_cited_sources)
}

resource "terraform_data" "architecture" {
  input = {
    version           = "v1"
    input_fingerprint = local.input_fingerprint
    planes            = { for id, m in module.plane : id => m.plane }
    sources           = { for id, m in module.source : id => m.source }
    edges             = local.all_edges
    uncited_sources   = sort(tolist(local.uncited_sources))
  }

  lifecycle {
    precondition {
      condition     = length(local.orphan_planes) == 0
      error_message = "Planes with no flows in or out: ${join(", ", local.orphan_planes)}. Every plane must connect to the graph."
    }
    precondition {
      condition     = length(local.planes) > 0
      error_message = "No planes found under blueprint/architecture-planes."
    }
  }
}
