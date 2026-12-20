output "architecture" {
  description = "The verified architecture. build.ps1 writes this to docs/architecture.json; render/render.ps1 compiles it into diagrams and markdown."
  value       = terraform_data.architecture.output
}

output "input_fingerprint" {
  description = "sha256 over every input file. Same fingerprint, same architecture."
  value       = local.input_fingerprint
}
