resource "cloudflare_zero_trust_organization" "this" {
  account_id = var.account_id

  name                        = var.org_name
  auth_domain                 = var.auth_domain
  allow_authenticate_via_warp = var.allow_authenticate_via_warp
  is_ui_read_only             = var.is_ui_read_only
  warp_auth_non_browser_401   = var.warp_auth_non_browser_401
  strict_service_token_auth   = var.strict_service_token_auth
  deny_unmatched_requests     = var.deny_unmatched_requests

  lifecycle {
    prevent_destroy = true
  }
}
