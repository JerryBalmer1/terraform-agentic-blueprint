variable "record" {
  description = "One entry from sources/registry.json. A source is a point-in-time download of a document, identified by its sha256."
  type = object({
    id           = string
    title        = string
    authors      = list(string)
    url          = string
    kind         = string # pdf | html
    retrieved_at = string # ISO-8601 UTC, filled by sources/fetch.ps1
    sha256       = string # lowercase hex, filled by sources/fetch.ps1
  })

  validation {
    condition     = can(regex("^SRC-[0-9]{3}$", var.record.id))
    error_message = "source.id must look like SRC-001."
  }
  validation {
    condition     = can(regex("^https://", var.record.url))
    error_message = "source.url must be https."
  }
  validation {
    condition     = contains(["pdf", "html"], var.record.kind)
    error_message = "source.kind must be pdf or html."
  }
  validation {
    condition     = can(regex("^[a-f0-9]{64}$", var.record.sha256))
    error_message = "source.sha256 is missing or malformed. Run sources/fetch.ps1 first. The blueprint does not plan against an unhashed source."
  }
  validation {
    condition     = can(regex("^[A-Za-z0-9 .,:;()'/_-]+$", var.record.title))
    error_message = "source.title contains characters outside the safe label set."
  }
}

variable "raw_dir" {
  description = "Absolute or root-relative path to sources/raw, where downloaded files live as <sha256>.<kind>."
  type        = string
}
