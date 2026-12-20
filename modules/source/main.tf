# modules/source
#
# Contract: a source is only "in the blueprint" if the file named by its hash
# exists on disk and hashes to exactly that value. Anything else fails the plan.

locals {
  local_path  = "${var.raw_dir}/${var.record.sha256}.${var.record.kind}"
  file_exists = fileexists(local.local_path)
  actual_hash = local.file_exists ? filesha256(local.local_path) : ""
}

resource "terraform_data" "source" {
  input = merge(var.record, {
    local_path = local.local_path
  })

  lifecycle {
    precondition {
      condition     = local.file_exists
      error_message = "Source ${var.record.id}: expected ${local.local_path} on disk. Run sources/fetch.ps1."
    }
    precondition {
      condition     = local.actual_hash == var.record.sha256
      error_message = "Source ${var.record.id}: file on disk hashes to ${local.actual_hash}, registry says ${var.record.sha256}. Content drifted; re-fetch or re-pin."
    }
  }
}

output "source" {
  description = "The verified source record, including its local path."
  value       = terraform_data.source.output
}
