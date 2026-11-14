data "http" "oidc" {
  url = "https://${var.auth0_domain}/.well-known/openid-configuration"

  request_headers = {
    Accept = "application/json"
  }

  lifecycle {
    postcondition {
      condition     = self.status_code == 200
      error_message = "OIDC discovery for ${var.auth0_domain} returned HTTP ${self.status_code}."
    }
  }
}

locals {
  oidc = jsondecode(data.http.oidc.response_body)
}
