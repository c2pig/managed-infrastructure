module "entra_ciam" {
  source = "../../../../modules/entra-external-ciam"

  tenant_id             = var.tenant_id
  tenant_subdomain      = var.tenant_subdomain
  app_display_name      = var.app_display_name
  redirect_uris         = var.redirect_uris
  privileged_group_name = var.privileged_group_name
}

# State continuity blocks for migrating pre-refactor root resources into module.entra_ciam
moved {
  from = azuread_service_principal.msgraph
  to   = module.entra_ciam.azuread_service_principal.msgraph
}

moved {
  from = azuread_application.lab1_ciam
  to   = module.entra_ciam.azuread_application.ciam
}

moved {
  from = azuread_service_principal.lab1_ciam
  to   = module.entra_ciam.azuread_service_principal.ciam
}

moved {
  from = azuread_application_password.lab1_ciam
  to   = module.entra_ciam.azuread_application_password.ciam
}

moved {
  from = azuread_app_role_assignment.graph_perms
  to   = module.entra_ciam.azuread_app_role_assignment.graph_perms
}

moved {
  from = azuread_group.lab1_privileged
  to   = module.entra_ciam.azuread_group.privileged
}
