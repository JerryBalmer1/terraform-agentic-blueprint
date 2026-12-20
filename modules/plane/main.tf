# modules/plane
#
# Contract: a plane is a typed statement of what a part of the system is for,
# what it may touch, what it must not touch, and what the cited research says
# goes wrong there. Cross-references (sources, other planes) are checked here,
# not trusted.

locals {
  cited_sources = toset(flatten(concat(
    [for t in var.plane.threats : t.source_ids],
    [for c in var.plane.controls : c.source_ids],
  )))
  unresolved_sources = setsubtract(local.cited_sources, var.known_source_ids)
  unresolved_flows   = setsubtract(toset(var.plane.flows_to), var.known_plane_ids)
  unmitigated = [
    for t in var.plane.threats : t.id
    if length([for c in var.plane.controls : c.id if contains(c.mitigates, t.id)]) == 0
  ]
}

resource "terraform_data" "plane" {
  input = merge(var.plane, {
    cited_sources = sort(tolist(local.cited_sources))
    unmitigated   = local.unmitigated
  })

  lifecycle {
    precondition {
      condition     = length(local.unresolved_sources) == 0
      error_message = "Plane ${var.plane.id} cites source ids not in the registry: ${join(", ", local.unresolved_sources)}."
    }
    precondition {
      condition     = length(local.unresolved_flows) == 0
      error_message = "Plane ${var.plane.id} flows to unknown planes: ${join(", ", local.unresolved_flows)}."
    }
    precondition {
      condition     = !contains(var.plane.flows_to, var.plane.id)
      error_message = "Plane ${var.plane.id} flows to itself."
    }
  }
}

output "plane" {
  description = "The verified plane record plus derived fields (cited_sources, unmitigated)."
  value       = terraform_data.plane.output
}
