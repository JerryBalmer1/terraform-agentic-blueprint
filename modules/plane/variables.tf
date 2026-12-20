variable "plane" {
  description = "One plane of the architecture, loaded from blueprint/architecture-planes/<id>.json."
  type = object({
    id             = string # <name>-plane, e.g. control-plane
    name           = string
    purpose        = string
    isolation_tier = string # network | host | rootless-container | qemu-vm
    may_read       = list(string)
    may_write      = list(string)
    may_not        = list(string)
    flows_to       = list(string) # plane ids this plane hands artifacts to
    threats = list(object({
      id         = string # THR-<slug>
      title      = string
      claim      = string # what the cited sources establish, one sentence
      source_ids = list(string)
    }))
    controls = list(object({
      id         = string # CTL-<slug>
      title      = string
      claim      = string
      mitigates  = list(string) # threat ids, in this plane
      source_ids = list(string)
    }))
    tags = map(string)
  })

  validation {
    condition     = can(regex("^[a-z0-9-]+-plane$", var.plane.id))
    error_message = "plane.id must be lowercase and end in -plane, e.g. control-plane."
  }
  validation {
    condition     = contains(["network", "host", "rootless-container", "qemu-vm"], var.plane.isolation_tier)
    error_message = "plane.isolation_tier must be network, host, rootless-container or qemu-vm."
  }
  validation {
    condition = alltrue([
      for s in concat([var.plane.name, var.plane.purpose], var.plane.may_read, var.plane.may_write, var.plane.may_not) :
      can(regex("^[A-Za-z0-9 .,:;()'/_-]+$", s))
    ])
    error_message = "plane labels contain characters outside the safe label set. Labels flow into diagrams; keep them plain."
  }
  validation {
    condition     = alltrue([for t in var.plane.threats : can(regex("^THR-[a-z0-9-]+$", t.id))])
    error_message = "threat ids must look like THR-indirect-injection."
  }
  validation {
    condition     = alltrue([for c in var.plane.controls : can(regex("^CTL-[a-z0-9-]+$", c.id))])
    error_message = "control ids must look like CTL-plan-then-execute."
  }
  validation {
    condition     = alltrue([for t in var.plane.threats : length(t.source_ids) > 0])
    error_message = "every threat must cite at least one source id."
  }
  validation {
    condition     = alltrue([for c in var.plane.controls : length(c.source_ids) > 0])
    error_message = "every control must cite at least one source id."
  }
  validation {
    condition = alltrue([
      for s in concat(
        [for t in var.plane.threats : t.title],
        [for t in var.plane.threats : t.claim],
        [for c in var.plane.controls : c.title],
        [for c in var.plane.controls : c.claim],
      ) : can(regex("^[A-Za-z0-9 .,:;()'/_-]+$", s))
    ])
    error_message = "threat/control titles and claims contain characters outside the safe label set."
  }
  validation {
    condition = alltrue([
      for s in flatten([for t in var.plane.threats : t.source_ids]) : can(regex("^SRC-[0-9]{3}$", s))
    ])
    error_message = "threat source_ids must look like SRC-001."
  }
  validation {
    condition = alltrue([
      for s in flatten([for c in var.plane.controls : c.source_ids]) : can(regex("^SRC-[0-9]{3}$", s))
    ])
    error_message = "control source_ids must look like SRC-001."
  }
  validation {
    condition = alltrue([
      for s in flatten([for c in var.plane.controls : c.mitigates]) :
      contains([for t in var.plane.threats : t.id], s)
    ])
    error_message = "a control mitigates a threat id that is not declared in this plane."
  }
}

variable "known_source_ids" {
  description = "Set of source ids present in the registry. Every citation in this plane must resolve into it."
  type        = set(string)
}

variable "known_plane_ids" {
  description = "Set of all plane ids. Every flows_to target must resolve into it."
  type        = set(string)
}
