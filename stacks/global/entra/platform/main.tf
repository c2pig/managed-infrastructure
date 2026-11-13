data "azuread_client_config" "current" {}

data "azuread_domains" "verified" {}

locals {
  default_domains = [
    for d in data.azuread_domains.verified.domains : d.domain_name if d.default
  ]

  initial_domains = [
    for d in data.azuread_domains.verified.domains : d.domain_name if d.initial
  ]

  managed_domains = [
    for d in data.azuread_domains.verified.domains : d.domain_name if d.verified
  ]
}
