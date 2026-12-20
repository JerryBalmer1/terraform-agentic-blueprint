@{
  RootModule        = 'TerraformAgenticBlueprint.psm1'
  ModuleVersion     = '0.1.0'
  GUID              = '6f1d3a52-8c0e-4b7a-9d21-3e5f7a0c4b19'
  Author            = 'terraform-agentic-blueprint'
  Description       = 'Tool surface for terraform-agentic-blueprint: lint, fetch, build, render, plan-change callout, ledger verify.'
  PowerShellVersion = '7.2'
  FunctionsToExport = @('Get-TabRepoRoot', 'Test-TabBlueprint', 'Get-TabPlanChange', 'Get-TabLedger', 'Invoke-TabFetch', 'Invoke-TabRender', 'Invoke-TabBuild')
  CmdletsToExport   = @()
  VariablesToExport = @()
  AliasesToExport   = @()
}
