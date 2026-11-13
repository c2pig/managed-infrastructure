provider "azuread" {
  tenant_id = var.tenant_id != "" ? var.tenant_id : null
  use_cli   = true
}
